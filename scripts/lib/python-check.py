#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib static checker (P1-P5).

Uses CPython's C compiler + single-pass bytecode inspection for fast,
Ruff-grade checking across large Python trees without third-party dependencies.
"""

from __future__ import annotations

import builtins
import dis
import json
import multiprocessing as mp
import opcode
import os
import re
import sys
import types
import warnings

SKIP_DIRS = frozenset({
    ".git",
    "node_modules",
    "__pycache__",
    ".venv",
    "venv",
    ".godot",
    "dist",
})

BUILTINS = frozenset(dir(builtins)) | frozenset({"__builtins__"})
MODULE_DUNDERS = frozenset({
    "__name__",
    "__file__",
    "__doc__",
    "__package__",
    "__spec__",
    "__loader__",
    "__cached__",
    "__builtins__",
    "__annotations__",
})
CLASS_DUNDERS = frozenset({
    "__name__",
    "__module__",
    "__qualname__",
    "__doc__",
    "__annotations__",
    "__firstlineno__",
    "__static_attributes__",
    "__type_params__",
    "__classcell__",
    "__classdict__",
    "__classdictcell__",
})

IS_LITERAL_WARN_RE = re.compile(r'"is(?: not)?" with .* literal')
OPMAP = opcode.opmap
HAVE_ARGUMENT = opcode.HAVE_ARGUMENT
EXTENDED_ARG = OPMAP["EXTENDED_ARG"]
LOAD_CONST = OPMAP.get("LOAD_CONST", -1)
LOAD_SMALL_INT = OPMAP.get("LOAD_SMALL_INT", -1)
LOAD_COMMON_CONSTANT = OPMAP.get("LOAD_COMMON_CONSTANT", -1)
LOAD_NAME = OPMAP.get("LOAD_NAME", -1)
STORE_NAME = OPMAP.get("STORE_NAME", -1)
LOAD_GLOBAL = OPMAP.get("LOAD_GLOBAL", -1)
STORE_GLOBAL = OPMAP.get("STORE_GLOBAL", -1)
LOAD_FAST = OPMAP.get("LOAD_FAST", -1)
LOAD_FAST_BORROW = OPMAP.get("LOAD_FAST_BORROW", -1)
LOAD_FAST_CHECK = OPMAP.get("LOAD_FAST_CHECK", -1)
STORE_FAST = OPMAP.get("STORE_FAST", -1)
LOAD_FAST_LOAD_FAST = OPMAP.get("LOAD_FAST_LOAD_FAST", -1)
LOAD_FAST_BORROW_LOAD_FAST_BORROW = OPMAP.get("LOAD_FAST_BORROW_LOAD_FAST_BORROW", -1)
STORE_FAST_LOAD_FAST = OPMAP.get("STORE_FAST_LOAD_FAST", -1)
STORE_FAST_STORE_FAST = OPMAP.get("STORE_FAST_STORE_FAST", -1)
LOAD_DEREF = OPMAP.get("LOAD_DEREF", -1)
STORE_DEREF = OPMAP.get("STORE_DEREF", -1)
DELETE_FAST = OPMAP.get("DELETE_FAST", -1)
DELETE_DEREF = OPMAP.get("DELETE_DEREF", -1)
LOAD_FROM_DICT_OR_GLOBALS = OPMAP.get("LOAD_FROM_DICT_OR_GLOBALS", -1)
LOAD_BUILD_CLASS = OPMAP.get("LOAD_BUILD_CLASS", -1)
BUILD_CONST_KEY_MAP = OPMAP.get("BUILD_CONST_KEY_MAP", -1)
BUILD_MAP = OPMAP.get("BUILD_MAP", -1)
BUILD_TUPLE = OPMAP.get("BUILD_TUPLE", -1)
UNARY_NEGATIVE = OPMAP.get("UNARY_NEGATIVE", -1)
DICT_UPDATE = OPMAP.get("DICT_UPDATE", -1)
LOAD_GLOBAL_SHIFT = 1 if sys.version_info >= (3, 11) else 0
UNIFIED_LOCALSPLUS = sys.version_info >= (3, 11)
HAS_LOAD_FAST_CHECK = LOAD_FAST_CHECK >= 0

_RAW_CACHE = getattr(dis, "_inline_cache_entries", None)
if _RAW_CACHE is None:
    _RAW_CACHE = getattr(opcode, "_inline_cache_entries", None)
if isinstance(_RAW_CACHE, dict):
    INLINE_CACHE = tuple(
        2 * _RAW_CACHE.get(
            op,
            _RAW_CACHE.get(opcode.opname[op], 0) if op < len(opcode.opname) else 0,
        )
        for op in range(256)
    )
elif isinstance(_RAW_CACHE, (list, tuple)):
    INLINE_CACHE = tuple(2 * (_RAW_CACHE[op] if op < len(_RAW_CACHE) else 0) for op in range(256))
else:
    INLINE_CACHE = tuple(0 for _ in range(256))


def _detect_star_import() -> tuple[int, int | None]:
    probe = compile("from x import *", "<probe>", "exec", dont_inherit=True)
    for instr in dis.get_instructions(probe):
        if instr.opname == "IMPORT_STAR":
            return instr.opcode, None
        if instr.opname == "CALL_INTRINSIC_1" and instr.arg == 2:
            return instr.opcode, 2
    return -1, None


STAR_OP, STAR_ARG = _detect_star_import()

_WARN_SINK: list[tuple[str, int]] = []


def _capture_warning(message, category, filename, lineno, file=None, line=None):
    if issubclass(category, SyntaxWarning):
        _WARN_SINK.append((str(message), lineno or 1))


def _install_warning_hook() -> None:
    warnings.simplefilter("always", SyntaxWarning)
    warnings.showwarning = _capture_warning


def _line_for_offset(co: types.CodeType, offset: int) -> int:
    for start, end, line in co.co_lines():
        if start <= offset < end:
            return line or co.co_firstlineno
    return co.co_firstlineno


def _collect_module_globals(co: types.CodeType, out: set[str], is_module: bool) -> bool:
    has_star = False
    code = co.co_code
    names = co.co_names
    if names and (is_module or STORE_GLOBAL in code[::2]):
        n = len(code)
        i = 0
        ext = 0
        cache = INLINE_CACHE
        while i < n:
            op = code[i]
            arg = code[i + 1] if op >= HAVE_ARGUMENT else 0
            if op == EXTENDED_ARG:
                ext = (ext | arg) << 8
                i += 2
                continue
            full_arg = ext | arg
            ext = 0
            if op == STORE_GLOBAL:
                out.add(names[full_arg])
            elif is_module:
                if op == STORE_NAME:
                    out.add(names[full_arg])
                elif op == STAR_OP and (STAR_ARG is None or full_arg == STAR_ARG):
                    has_star = True
            i += 2 + cache[op]
    for c in co.co_consts:
        if isinstance(c, types.CodeType):
            _collect_module_globals(c, out, False)
    return has_star


SWAP_OP = OPMAP.get("SWAP", -1)
COPY_OP = OPMAP.get("COPY", -1)
JUMP_OPS = frozenset(opcode.hasjrel) | frozenset(opcode.hasjabs)
UNCONDITIONAL_END_OPS = frozenset(
    OPMAP[name]
    for name in (
        "JUMP_FORWARD",
        "JUMP_BACKWARD",
        "JUMP_BACKWARD_NO_INTERRUPT",
        "JUMP_ABSOLUTE",
        "RETURN_VALUE",
        "RETURN_CONST",
        "RAISE_VARARGS",
        "RERAISE",
    )
    if name in OPMAP
)


def _apply_stack_effect(stack: list[tuple[int, object]], eff: int) -> None:
    if eff < 0:
        drop = -eff
        if drop >= len(stack):
            stack.clear()
        else:
            del stack[-drop:]
    elif eff > 0:
        for _ in range(eff):
            stack.append((0, None))


def _check_build_map_dups(rel_path: str, co: types.CodeType, findings: list[dict]) -> None:
    consts = co.co_consts
    stack: list[tuple[int, object]] = []
    saved_stacks: dict[int, list[tuple[int, object]]] = {}
    prev_unconditional = False
    for instr in dis.get_instructions(co):
        offset = instr.offset
        if offset in saved_stacks:
            saved = saved_stacks[offset]
            if prev_unconditional or len(saved) != len(stack):
                stack = list(saved)
        prev_unconditional = False

        op = instr.opcode
        arg = instr.arg
        full_arg = arg or 0
        if op in JUMP_OPS and isinstance(instr.argval, int) and instr.argval > offset:
            try:
                jump_eff = dis.stack_effect(op, arg, jump=True)
            except ValueError:
                jump_eff = None
            if jump_eff is not None and instr.argval not in saved_stacks:
                snap = list(stack)
                _apply_stack_effect(snap, jump_eff)
                saved_stacks[instr.argval] = snap

        if op in UNCONDITIONAL_END_OPS:
            prev_unconditional = True
            stack.clear()
            continue

        if op == SWAP_OP and 2 <= full_arg <= len(stack):
            stack[-1], stack[-full_arg] = stack[-full_arg], stack[-1]
            continue
        if op == COPY_OP and 1 <= full_arg <= len(stack):
            stack.append(stack[-full_arg])
            continue
        if op == BUILD_MAP:
            if full_arg == 0:
                stack.append((2, (set(), set())))
                continue
            needed = 2 * full_arg
            if len(stack) >= needed:
                slice_items = stack[-needed:]
                seen_keys: set = set()
                reported_keys: set = set()
                for idx in range(0, needed, 2):
                    kind, key_val = slice_items[idx]
                    if kind != 1:
                        continue
                    try:
                        if key_val in seen_keys:
                            if key_val not in reported_keys:
                                reported_keys.add(key_val)
                                findings.append({
                                    "rule": "P3",
                                    "file": rel_path,
                                    "line": _line_for_offset(co, offset),
                                    "message": f"duplicate dictionary key {key_val!r}",
                                })
                        else:
                            seen_keys.add(key_val)
                    except TypeError:
                        pass
                del stack[-needed:]
                stack.append((2, (seen_keys, reported_keys)))
                continue
            stack.clear()
            stack.append((0, None))
            continue
        if op == BUILD_CONST_KEY_MAP and full_arg > 0:
            needed = full_arg + 1
            if len(stack) >= needed:
                key_kind, key_tuple = stack[-1]
                del stack[-needed:]
                if key_kind == 1 and isinstance(key_tuple, tuple):
                    seen_const: set = set()
                    for k in key_tuple:
                        try:
                            seen_const.add(k)
                        except TypeError:
                            pass
                    stack.append((2, (seen_const, set())))
                else:
                    stack.append((0, None))
                continue
            stack.clear()
            stack.append((0, None))
            continue
        if op == DICT_UPDATE and full_arg >= 1:
            if len(stack) >= full_arg + 1:
                src_kind, src_val = stack.pop()
                tgt_kind, tgt_val = stack[-full_arg]
                if src_kind == 2 and tgt_kind == 2:
                    src_seen, _ = src_val
                    tgt_seen, tgt_reported = tgt_val
                    for key_val in src_seen:
                        try:
                            if key_val in tgt_seen:
                                if key_val not in tgt_reported:
                                    tgt_reported.add(key_val)
                                    findings.append({
                                        "rule": "P3",
                                        "file": rel_path,
                                        "line": _line_for_offset(co, offset),
                                        "message": f"duplicate dictionary key {key_val!r}",
                                    })
                            else:
                                tgt_seen.add(key_val)
                        except TypeError:
                            pass
                continue
            stack.clear()
            continue
        if op == LOAD_CONST and full_arg < len(consts):
            stack.append((1, consts[full_arg]))
            continue
        if op == LOAD_SMALL_INT:
            stack.append((1, full_arg))
            continue
        if op == LOAD_COMMON_CONSTANT:
            stack.append((1, instr.argval))
            continue
        if op == BUILD_TUPLE:
            if full_arg == 0:
                stack.append((1, ()))
                continue
            if len(stack) >= full_arg:
                items = stack[-full_arg:]
                del stack[-full_arg:]
                if all(k == 1 for k, _ in items):
                    stack.append((1, tuple(v for _, v in items)))
                else:
                    stack.append((0, None))
                continue
            stack.clear()
            stack.append((0, None))
            continue
        if op == UNARY_NEGATIVE and stack:
            top_k, top_v = stack[-1]
            if top_k == 1 and isinstance(top_v, (int, float, complex)) and not isinstance(top_v, bool):
                stack[-1] = (1, -top_v)
            else:
                stack[-1] = (0, None)
            continue
        try:
            eff = dis.stack_effect(op, arg if op >= HAVE_ARGUMENT else None, jump=False)
        except ValueError:
            stack.clear()
            continue
        _apply_stack_effect(stack, eff)


def _localsplus_names(co: types.CodeType) -> list[str]:
    varnames = list(co.co_varnames)
    if not co.co_cellvars and not co.co_freevars:
        return varnames
    varset = set(varnames)
    extras = [n for n in co.co_cellvars if n not in varset]
    return varnames + extras + list(co.co_freevars)


def _param_count(co: types.CodeType) -> int:
    nparams = co.co_argcount + co.co_kwonlyargcount
    if co.co_flags & 0x04:
        nparams += 1
    if co.co_flags & 0x08:
        nparams += 1
    return min(nparams, len(co.co_varnames))


def _initial_bound_locals(co: types.CodeType, localsplus: list[str]) -> set[int]:
    bound = set(range(_param_count(co)))
    if UNIFIED_LOCALSPLUS and co.co_freevars:
        free_start = len(localsplus) - len(co.co_freevars)
        for idx in range(free_start, len(localsplus)):
            bound.add(idx)
    return bound


def _initial_bound_cells(co: types.CodeType) -> tuple[list[str], set[int]]:
    cellfree = list(co.co_cellvars) + list(co.co_freevars)
    param_names = set(co.co_varnames[: _param_count(co)])
    bound: set[int] = set()
    ncells = len(co.co_cellvars)
    for idx, name in enumerate(co.co_cellvars):
        if name in param_names:
            bound.add(idx)
    for idx in range(ncells, len(cellfree)):
        bound.add(idx)
    return cellfree, bound


def _check_code_obj(
    rel_path: str,
    co: types.CodeType,
    mod_bound: set[str],
    mod_star: bool,
    findings: list[dict],
    is_module: bool = False,
    is_class: bool = False,
    in_function: bool = False,
) -> None:
    code = co.co_code
    ops = code[::2]
    consts = co.co_consts
    names = co.co_names
    child_codes = [c for c in consts if isinstance(c, types.CodeType)]

    unknown_names = any(n not in mod_bound and n not in BUILTINS for n in names)
    has_cell_deref = (
        not is_module
        and not is_class
        and bool(co.co_cellvars)
        and LOAD_DEREF >= 0
        and LOAD_DEREF in ops
    )
    has_delete_local = (
        not is_module
        and not is_class
        and (
            (DELETE_FAST >= 0 and DELETE_FAST in ops)
            or (
                bool(co.co_cellvars or co.co_freevars)
                and DELETE_DEREF >= 0
                and DELETE_DEREF in ops
            )
        )
    )
    has_lfc = (
        (HAS_LOAD_FAST_CHECK and LOAD_FAST_CHECK in ops)
        or (not HAS_LOAD_FAST_CHECK and not is_module and not is_class and LOAD_FAST in ops)
        or has_cell_deref
        or has_delete_local
    )
    has_map = (
        (BUILD_CONST_KEY_MAP >= 0 and BUILD_CONST_KEY_MAP in ops)
        or (BUILD_MAP >= 0 and BUILD_MAP in ops)
        or (DICT_UPDATE >= 0 and DICT_UPDATE in ops)
    )
    has_cls = bool(child_codes) and LOAD_BUILD_CLASS >= 0 and LOAD_BUILD_CLASS in ops

    class_codes: set[types.CodeType] = set()
    if is_module or is_class or unknown_names or has_lfc or has_map or has_cls:
        stored_local_names: set[str] = set(
            MODULE_DUNDERS if is_module else (CLASS_DUNDERS if is_class else ())
        )
        class_star = False
        check_locals = has_lfc and not is_module and not is_class
        localsplus = _localsplus_names(co) if check_locals else []
        bound_locals = _initial_bound_locals(co, localsplus) if check_locals else set()
        deleted_locals: set[int] = set()
        reported_locals: set[int] = set()
        if check_locals and not UNIFIED_LOCALSPLUS and (co.co_cellvars or co.co_freevars):
            cellfree, bound_cells = _initial_bound_cells(co)
        else:
            cellfree, bound_cells = [], set()
        reported_cells: set[int] = set()

        prev_const_idx = -1
        saw_build_class = False
        saw_build_map = False
        n = len(code)
        cache = INLINE_CACHE
        i = 0
        ext = 0
        while i < n:
            op = code[i]
            arg = code[i + 1] if op >= HAVE_ARGUMENT else 0
            if op == EXTENDED_ARG:
                ext = (ext | arg) << 8
                i += 2
                continue
            full_arg = ext | arg
            ext = 0
            offset = i
            i += 2 + cache[op]

            if op == LOAD_CONST:
                prev_const_idx = full_arg
                if saw_build_class and full_arg < len(consts):
                    val = consts[full_arg]
                    if isinstance(val, types.CodeType):
                        class_codes.add(val)
                        saw_build_class = False
                continue

            if op == BUILD_CONST_KEY_MAP:
                if prev_const_idx >= 0 and prev_const_idx < len(consts):
                    keys = consts[prev_const_idx]
                    if isinstance(keys, tuple) and len(keys) > 1:
                        try:
                            if len(set(keys)) < len(keys):
                                seen: set = set()
                                reported: set = set()
                                for k in keys:
                                    if k in seen:
                                        if k not in reported:
                                            reported.add(k)
                                            findings.append({
                                                "rule": "P3",
                                                "file": rel_path,
                                                "line": _line_for_offset(co, offset),
                                                "message": f"duplicate dictionary key {k!r}",
                                            })
                                    else:
                                        seen.add(k)
                        except TypeError:
                            pass
                prev_const_idx = -1
                continue

            prev_const_idx = -1

            if (op == BUILD_MAP and full_arg > 1) or op == DICT_UPDATE:
                saw_build_map = True
                continue
            if op == LOAD_BUILD_CLASS:
                saw_build_class = True
                continue
            if op == STAR_OP and (STAR_ARG is None or full_arg == STAR_ARG):
                if is_class:
                    class_star = True
                continue
            if op == STORE_NAME:
                stored_local_names.add(names[full_arg])
                continue
            if op == STORE_GLOBAL:
                if is_module or is_class:
                    stored_local_names.add(names[full_arg])
                continue
            if op == LOAD_GLOBAL:
                if not mod_star:
                    name = names[full_arg >> LOAD_GLOBAL_SHIFT]
                    if name not in mod_bound and name not in BUILTINS:
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"undefined name '{name}'",
                        })
                continue
            if op == LOAD_FROM_DICT_OR_GLOBALS:
                name = names[full_arg]
                if (
                    not mod_star
                    and not class_star
                    and name not in stored_local_names
                    and name not in mod_bound
                    and name not in BUILTINS
                ):
                    findings.append({
                        "rule": "P2",
                        "file": rel_path,
                        "line": _line_for_offset(co, offset),
                        "message": f"undefined name '{name}'",
                    })
                continue
            if op == LOAD_NAME:
                name = names[full_arg]
                if is_module:
                    if not mod_star and name not in stored_local_names and name not in BUILTINS:
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"undefined name '{name}'",
                        })
                elif is_class:
                    if (
                        not (in_function and name in co.co_freevars)
                        and not mod_star
                        and not class_star
                    ):
                        if (
                            name not in stored_local_names
                            and name not in mod_bound
                            and name not in BUILTINS
                        ):
                            findings.append({
                                "rule": "P2",
                                "file": rel_path,
                                "line": _line_for_offset(co, offset),
                                "message": f"undefined name '{name}'",
                            })
                continue

            if check_locals:
                if op == STORE_FAST:
                    bound_locals.add(full_arg)
                    deleted_locals.discard(full_arg)
                elif op == STORE_DEREF:
                    if UNIFIED_LOCALSPLUS:
                        bound_locals.add(full_arg)
                        deleted_locals.discard(full_arg)
                    else:
                        bound_cells.add(full_arg)
                elif op == DELETE_FAST:
                    bound_locals.discard(full_arg)
                    deleted_locals.add(full_arg)
                elif op == DELETE_DEREF:
                    if UNIFIED_LOCALSPLUS:
                        bound_locals.discard(full_arg)
                        deleted_locals.add(full_arg)
                    else:
                        bound_cells.discard(full_arg)
                elif op == STORE_FAST_STORE_FAST:
                    first = full_arg >> 4
                    second = full_arg & 0xF
                    bound_locals.add(first)
                    bound_locals.add(second)
                    deleted_locals.discard(first)
                    deleted_locals.discard(second)
                elif op == STORE_FAST_LOAD_FAST:
                    first = full_arg >> 4
                    bound_locals.add(first)
                    deleted_locals.discard(first)
                    second = full_arg & 0xF
                    if second not in bound_locals and second not in reported_locals:
                        reported_locals.add(second)
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"local variable '{localsplus[second]}' referenced before assignment",
                        })
                elif op == LOAD_FAST_CHECK or (
                    (op == LOAD_FAST or op == LOAD_FAST_BORROW)
                    and (not HAS_LOAD_FAST_CHECK or full_arg in deleted_locals)
                ):
                    if full_arg not in bound_locals and full_arg not in reported_locals:
                        reported_locals.add(full_arg)
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"local variable '{localsplus[full_arg]}' referenced before assignment",
                        })
                elif op == LOAD_DEREF:
                    if UNIFIED_LOCALSPLUS:
                        if full_arg not in bound_locals and full_arg not in reported_locals:
                            reported_locals.add(full_arg)
                            findings.append({
                                "rule": "P2",
                                "file": rel_path,
                                "line": _line_for_offset(co, offset),
                                "message": f"local variable '{localsplus[full_arg]}' referenced before assignment",
                            })
                    elif full_arg not in bound_cells and full_arg not in reported_cells:
                        reported_cells.add(full_arg)
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"local variable '{cellfree[full_arg]}' referenced before assignment",
                        })
                elif op == LOAD_FAST_LOAD_FAST or op == LOAD_FAST_BORROW_LOAD_FAST_BORROW:
                    for idx in (full_arg >> 4, full_arg & 0xF):
                        if (
                            (not HAS_LOAD_FAST_CHECK or idx in deleted_locals)
                            and idx not in bound_locals
                            and idx not in reported_locals
                        ):
                            reported_locals.add(idx)
                            findings.append({
                                "rule": "P2",
                                "file": rel_path,
                                "line": _line_for_offset(co, offset),
                                "message": f"local variable '{localsplus[idx]}' referenced before assignment",
                            })

        if saw_build_map:
            _check_build_map_dups(rel_path, co, findings)

    if child_codes:
        child_in_fn = in_function or (not is_module and not is_class)
        for c in child_codes:
            _check_code_obj(
                rel_path,
                c,
                mod_bound,
                mod_star,
                findings,
                is_module=False,
                is_class=(c in class_codes),
                in_function=child_in_fn,
            )


def check_source(source: str | bytes, rel_path: str) -> list[dict]:
    findings: list[dict] = []
    _WARN_SINK.clear()
    try:
        co = compile(source, rel_path, "exec", dont_inherit=True)
    except SyntaxError as exc:
        findings.append({
            "rule": "P1",
            "file": rel_path,
            "line": exc.lineno or 1,
            "message": f"syntax error: {exc.msg}",
        })
        return findings
    for msg, lineno in _WARN_SINK:
        if "assertion is always true" in msg:
            findings.append({
                "rule": "P4",
                "file": rel_path,
                "line": lineno,
                "message": "assertion on non-empty tuple is always true",
            })
        elif IS_LITERAL_WARN_RE.search(msg):
            findings.append({
                "rule": "P5",
                "file": rel_path,
                "line": lineno,
                "message": msg,
            })

    mod_bound: set[str] = set(MODULE_DUNDERS)
    mod_star = _collect_module_globals(co, mod_bound, True)
    _check_code_obj(rel_path, co, mod_bound, mod_star, findings, is_module=True)
    return findings


def _check_file(entry: tuple[str, str]) -> list[dict]:
    abs_path, rel_path = entry
    with open(abs_path, "rb") as fh:
        raw = fh.read()
    return check_source(raw, rel_path)


def _check_batch(batch: list[tuple[str, str]]) -> list[dict]:
    _install_warning_hook()
    out: list[dict] = []
    for entry in batch:
        out.extend(_check_file(entry))
    return out


def discover_py_files(root: str) -> list[tuple[int, str, str]]:
    found: list[tuple[int, str, str]] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for name in filenames:
            if not name.endswith(".py"):
                continue
            abs_path = os.path.join(dirpath, name)
            rel_path = os.path.relpath(abs_path, root).replace(os.sep, "/")
            try:
                size = os.path.getsize(abs_path)
            except OSError:
                size = 0
            found.append((size, abs_path, rel_path))
    return found


def main(argv: list[str]) -> int:
    _install_warning_hook()
    if len(argv) >= 2 and argv[0] == "--stdin":
        rel_path = argv[1]
        source = sys.stdin.read()
        findings = check_source(source, rel_path)
        findings.sort(key=lambda f: (f["file"], f["line"], f["rule"], f["message"]))
        json.dump({"checkedFiles": 1, "findings": findings}, sys.stdout)
        sys.stdout.write("\n")
        return 0

    if len(argv) >= 1 and argv[0] == "--stdin-batch":
        items = json.loads(sys.stdin.read())
        results = []
        for item in items:
            findings = check_source(item["source"], item.get("relPath", "input.py"))
            findings.sort(key=lambda f: (f["file"], f["line"], f["rule"], f["message"]))
            results.append(findings)
        json.dump({"results": results}, sys.stdout)
        sys.stdout.write("\n")
        return 0

    root = os.path.abspath(argv[0]) if argv else os.getcwd()
    discovered = discover_py_files(root)
    discovered.sort(key=lambda item: (-item[0], item[2]))
    entries = [(abs_path, rel_path) for _, abs_path, rel_path in discovered]
    workers = min(max(1, os.cpu_count() or 1), 4, len(entries))

    findings: list[dict] = []
    if workers > 1 and hasattr(os, "fork") and len(entries) >= 16:
        buckets: list[list[tuple[str, str]]] = [[] for _ in range(workers)]
        loads = [0] * workers
        for size, abs_path, rel_path in discovered:
            idx = min(range(workers), key=loads.__getitem__)
            buckets[idx].append((abs_path, rel_path))
            loads[idx] += max(size, 1)
        ctx = mp.get_context("fork")
        with ctx.Pool(processes=workers) as pool:
            for part in pool.map(_check_batch, buckets):
                findings.extend(part)
    else:
        findings = _check_batch(entries)

    findings.sort(key=lambda f: (f["file"], f["line"], f["rule"], f["message"]))
    json.dump({"checkedFiles": len(entries), "findings": findings}, sys.stdout)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
