#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib static checker (P1-P5).

Uses CPython's C compiler + single-pass bytecode inspection for fast,
Ruff-grade checking across large Python trees without third-party dependencies.
"""

from __future__ import annotations

import ast
import builtins
import dis
import __future__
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
IF_TUPLE_RE = re.compile(rb"\b(?:el)?if\s*\((?:[^\n#]*,|\s*(?:#[^\n]*)?\n)")
FUTURE_ANNOTATIONS = __future__.annotations.compiler_flag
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
MAKE_FUNCTION = OPMAP.get("MAKE_FUNCTION", -1)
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
        check_locals = has_lfc and not is_module and not is_class and not has_delete_local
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

        if has_delete_local:
            _check_locals_with_del_cfg(rel_path, co, findings)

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


def _check_locals_with_del_cfg(rel_path: str, co: types.CodeType, findings: list[dict]) -> None:
    localsplus = _localsplus_names(co)
    bound = _initial_bound_locals(co, localsplus)
    saved_bound: dict[int, set[int]] = {}
    if not UNIFIED_LOCALSPLUS and (co.co_cellvars or co.co_freevars):
        cellfree, bound_cells = _initial_bound_cells(co)
    else:
        cellfree, bound_cells = [], set()
    saved_cells: dict[int, set[int]] = {}
    reported_locals: set[int] = set()
    reported_cells: set[int] = set()

    exc_targets: dict[int, list[int]] = {}
    parse_exc = getattr(dis, "_parse_exception_table", None)
    if callable(parse_exc):
        for entry in parse_exc(co):
            exc_targets.setdefault(entry.start, []).append(entry.target)

    def _save_state(target: int) -> None:
        if target in saved_bound:
            saved_bound[target] |= bound
        else:
            saved_bound[target] = set(bound)
        if not UNIFIED_LOCALSPLUS:
            if target in saved_cells:
                saved_cells[target] |= bound_cells
            else:
                saved_cells[target] = set(bound_cells)

    prev_unconditional = False
    for instr in dis.get_instructions(co):
        offset = instr.offset
        if offset in saved_bound:
            if prev_unconditional:
                bound = set(saved_bound[offset])
                if not UNIFIED_LOCALSPLUS:
                    bound_cells = set(saved_cells[offset])
            else:
                bound |= saved_bound[offset]
                if not UNIFIED_LOCALSPLUS:
                    bound_cells |= saved_cells[offset]
        prev_unconditional = False

        if offset in exc_targets:
            for target in exc_targets[offset]:
                if target > offset:
                    _save_state(target)

        op = instr.opcode
        full_arg = instr.arg or 0
        if op in JUMP_OPS and isinstance(instr.argval, int) and instr.argval > offset:
            _save_state(instr.argval)

        if op in UNCONDITIONAL_END_OPS:
            prev_unconditional = True
            continue

        if op == STORE_FAST:
            bound.add(full_arg)
        elif op == STORE_DEREF:
            if UNIFIED_LOCALSPLUS:
                bound.add(full_arg)
            else:
                bound_cells.add(full_arg)
        elif op == DELETE_FAST:
            bound.discard(full_arg)
        elif op == DELETE_DEREF:
            if UNIFIED_LOCALSPLUS:
                bound.discard(full_arg)
            else:
                bound_cells.discard(full_arg)
        elif op == STORE_FAST_STORE_FAST:
            bound.add(full_arg >> 4)
            bound.add(full_arg & 0xF)
        elif op == STORE_FAST_LOAD_FAST:
            bound.add(full_arg >> 4)
            second = full_arg & 0xF
            if second not in bound and second not in reported_locals:
                reported_locals.add(second)
                findings.append({
                    "rule": "P2",
                    "file": rel_path,
                    "line": _line_for_offset(co, offset),
                    "message": f"local variable '{localsplus[second]}' referenced before assignment",
                })
        elif op == LOAD_FAST_CHECK or (
            (op == LOAD_FAST or op == LOAD_FAST_BORROW) and not HAS_LOAD_FAST_CHECK
        ):
            if full_arg not in bound and full_arg not in reported_locals:
                reported_locals.add(full_arg)
                findings.append({
                    "rule": "P2",
                    "file": rel_path,
                    "line": _line_for_offset(co, offset),
                    "message": f"local variable '{localsplus[full_arg]}' referenced before assignment",
                })
        elif op == LOAD_DEREF:
            if UNIFIED_LOCALSPLUS:
                if full_arg not in bound and full_arg not in reported_locals:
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
            if not HAS_LOAD_FAST_CHECK:
                for idx in (full_arg >> 4, full_arg & 0xF):
                    if idx not in bound and idx not in reported_locals:
                        reported_locals.add(idx)
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": _line_for_offset(co, offset),
                            "message": f"local variable '{localsplus[idx]}' referenced before assignment",
                        })


def _code_has_annotations(co: types.CodeType) -> bool:
    if "__annotations__" in co.co_names:
        return True
    if MAKE_FUNCTION >= 0:
        code = co.co_code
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
            if op == MAKE_FUNCTION and (full_arg & 4):
                return True
            i += 2 + cache[op]
    return any(_code_has_annotations(c) for c in co.co_consts if isinstance(c, types.CodeType))


def _collect_target_names(node: ast.AST, out: set[str]) -> None:
    if isinstance(node, ast.Name):
        out.add(node.id)
    elif isinstance(node, (ast.Tuple, ast.List)):
        for elt in node.elts:
            _collect_target_names(elt, out)
    elif isinstance(node, ast.Starred):
        _collect_target_names(node.value, out)


def _collect_pattern_names(pat: ast.AST, out: set[str]) -> None:
    if isinstance(pat, ast.MatchAs):
        if pat.name:
            out.add(pat.name)
        if pat.pattern is not None:
            _collect_pattern_names(pat.pattern, out)
    elif isinstance(pat, ast.MatchStar):
        if pat.name:
            out.add(pat.name)
    elif isinstance(pat, ast.MatchSequence):
        for p in pat.patterns:
            _collect_pattern_names(p, out)
    elif isinstance(pat, ast.MatchMapping):
        if pat.rest:
            out.add(pat.rest)
        for p in pat.patterns:
            _collect_pattern_names(p, out)
    elif isinstance(pat, ast.MatchClass):
        for p in pat.patterns:
            _collect_pattern_names(p, out)
        for p in pat.kwd_patterns:
            _collect_pattern_names(p, out)
    elif isinstance(pat, ast.MatchOr):
        for p in pat.patterns:
            _collect_pattern_names(p, out)


def _collect_scope_bindings(stmts: list[ast.stmt], out: set[str]) -> None:
    stack: list[ast.AST] = list(stmts)
    while stack:
        node = stack.pop()
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            out.add(node.name)
            continue
        if isinstance(node, ast.Lambda):
            continue
        if isinstance(node, ast.Assign):
            for tgt in node.targets:
                _collect_target_names(tgt, out)
            stack.append(node.value)
        elif isinstance(node, ast.AnnAssign):
            _collect_target_names(node.target, out)
            if node.value is not None:
                stack.append(node.value)
        elif isinstance(node, ast.AugAssign):
            _collect_target_names(node.target, out)
            stack.append(node.value)
        elif isinstance(node, ast.NamedExpr):
            _collect_target_names(node.target, out)
            stack.append(node.value)
        elif isinstance(node, (ast.Import, ast.ImportFrom)):
            for alias in node.names:
                if alias.asname:
                    out.add(alias.asname)
                elif alias.name != "*":
                    out.add(alias.name.split(".", 1)[0])
        elif isinstance(node, (ast.For, ast.AsyncFor)):
            _collect_target_names(node.target, out)
            stack.extend(node.body)
            stack.extend(node.orelse)
            stack.append(node.iter)
        elif isinstance(node, (ast.With, ast.AsyncWith)):
            for item in node.items:
                if item.optional_vars is not None:
                    _collect_target_names(item.optional_vars, out)
                stack.append(item.context_expr)
            stack.extend(node.body)
        elif isinstance(node, ast.ExceptHandler):
            if node.name:
                out.add(node.name)
            stack.extend(node.body)
        elif isinstance(node, ast.Match):
            stack.append(node.subject)
            for case in node.cases:
                _collect_pattern_names(case.pattern, out)
                if case.guard is not None:
                    stack.append(case.guard)
                stack.extend(case.body)
        elif hasattr(ast, "TypeAlias") and isinstance(node, ast.TypeAlias):
            out.add(node.name.id)
        else:
            for child in ast.iter_child_nodes(node):
                if not isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef, ast.Lambda)):
                    stack.append(child)


def _type_param_names(node: ast.AST) -> set[str]:
    names: set[str] = set()
    for tp in getattr(node, "type_params", ()):
        name = getattr(tp, "name", None)
        if isinstance(name, str):
            names.add(name)
    return names


def _subscript_head_name(node: ast.expr) -> str | None:
    if isinstance(node, ast.Name):
        return node.id
    if isinstance(node, ast.Attribute):
        return node.attr
    return None


def _check_annotation_expr(
    expr: ast.expr,
    visible: set[str],
    mod_star: bool,
    rel_path: str,
    findings: list[dict],
    deferred: bool,
    line_override: int | None = None,
    allow_str_fwd: bool = True,
) -> None:
    line = line_override if line_override is not None else getattr(expr, "lineno", 1)
    if isinstance(expr, ast.Constant):
        if allow_str_fwd and isinstance(expr.value, str):
            try:
                parsed = ast.parse(expr.value, mode="eval")
            except SyntaxError as exc:
                findings.append({
                    "rule": "P1",
                    "file": rel_path,
                    "line": line,
                    "message": f"syntax error in forward annotation: {exc.msg}",
                })
                return
            _check_annotation_expr(
                parsed.body,
                visible,
                mod_star,
                rel_path,
                findings,
                deferred=True,
                line_override=line,
                allow_str_fwd=True,
            )
        return
    if isinstance(expr, ast.Name):
        if deferred and not mod_star and expr.id not in visible:
            findings.append({
                "rule": "P2",
                "file": rel_path,
                "line": line,
                "message": f"undefined name '{expr.id}'",
            })
        return
    if isinstance(expr, ast.Attribute):
        _check_annotation_expr(
            expr.value,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=False,
        )
        return
    if isinstance(expr, ast.Subscript):
        _check_annotation_expr(
            expr.value,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=allow_str_fwd,
        )
        head = _subscript_head_name(expr.value)
        if head == "Literal":
            return
        if head == "Annotated":
            if isinstance(expr.slice, ast.Tuple) and expr.slice.elts:
                _check_annotation_expr(
                    expr.slice.elts[0],
                    visible,
                    mod_star,
                    rel_path,
                    findings,
                    deferred=deferred,
                    line_override=line_override,
                    allow_str_fwd=allow_str_fwd,
                )
            return
        _check_annotation_expr(
            expr.slice,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=allow_str_fwd,
        )
        return
    if isinstance(expr, ast.BinOp):
        _check_annotation_expr(
            expr.left,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=allow_str_fwd,
        )
        _check_annotation_expr(
            expr.right,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=allow_str_fwd,
        )
        return
    if isinstance(expr, (ast.Tuple, ast.List)):
        for elt in expr.elts:
            _check_annotation_expr(
                elt,
                visible,
                mod_star,
                rel_path,
                findings,
                deferred=deferred,
                line_override=line_override,
                allow_str_fwd=allow_str_fwd,
            )
        return
    if isinstance(expr, ast.Starred):
        _check_annotation_expr(
            expr.value,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=allow_str_fwd,
        )
        return
    if isinstance(expr, ast.Call):
        _check_annotation_expr(
            expr.func,
            visible,
            mod_star,
            rel_path,
            findings,
            deferred=deferred,
            line_override=line_override,
            allow_str_fwd=False,
        )
        for arg in expr.args:
            _check_annotation_expr(
                arg,
                visible,
                mod_star,
                rel_path,
                findings,
                deferred=deferred,
                line_override=line_override,
                allow_str_fwd=False,
            )
        for kw in expr.keywords:
            _check_annotation_expr(
                kw.value,
                visible,
                mod_star,
                rel_path,
                findings,
                deferred=deferred,
                line_override=line_override,
                allow_str_fwd=False,
            )


def _check_all_value(
    value: ast.expr,
    rel_path: str,
    mod_bound: set[str],
    findings: list[dict],
) -> None:
    if isinstance(value, (ast.List, ast.Tuple)):
        for elt in value.elts:
            if isinstance(elt, ast.Constant) and isinstance(elt.value, str):
                if elt.value not in mod_bound and elt.value not in MODULE_DUNDERS:
                    findings.append({
                        "rule": "P2",
                        "file": rel_path,
                        "line": elt.lineno,
                        "message": f"undefined name '{elt.value}' in __all__",
                    })


def _check_module_all_stmts(
    stmts: list[ast.stmt],
    rel_path: str,
    mod_bound: set[str],
    findings: list[dict],
) -> None:
    for stmt in stmts:
        if isinstance(stmt, ast.Assign):
            if any(isinstance(t, ast.Name) and t.id == "__all__" for t in stmt.targets):
                _check_all_value(stmt.value, rel_path, mod_bound, findings)
        elif isinstance(stmt, ast.AnnAssign):
            if (
                isinstance(stmt.target, ast.Name)
                and stmt.target.id == "__all__"
                and stmt.value is not None
            ):
                _check_all_value(stmt.value, rel_path, mod_bound, findings)
        elif isinstance(stmt, ast.AugAssign):
            if (
                isinstance(stmt.target, ast.Name)
                and stmt.target.id == "__all__"
                and isinstance(stmt.op, ast.Add)
            ):
                _check_all_value(stmt.value, rel_path, mod_bound, findings)
        elif isinstance(stmt, ast.Expr) and isinstance(stmt.value, ast.Call):
            func = stmt.value.func
            if (
                isinstance(func, ast.Attribute)
                and isinstance(func.value, ast.Name)
                and func.value.id == "__all__"
                and len(stmt.value.args) == 1
            ):
                arg0 = stmt.value.args[0]
                if func.attr == "append" and isinstance(arg0, ast.Constant) and isinstance(arg0.value, str):
                    if arg0.value not in mod_bound and arg0.value not in MODULE_DUNDERS:
                        findings.append({
                            "rule": "P2",
                            "file": rel_path,
                            "line": arg0.lineno,
                            "message": f"undefined name '{arg0.value}' in __all__",
                        })
                elif func.attr == "extend":
                    _check_all_value(arg0, rel_path, mod_bound, findings)
        elif isinstance(stmt, ast.If):
            _check_module_all_stmts(stmt.body, rel_path, mod_bound, findings)
            _check_module_all_stmts(stmt.orelse, rel_path, mod_bound, findings)
        elif isinstance(stmt, ast.Try):
            _check_module_all_stmts(stmt.body, rel_path, mod_bound, findings)
            _check_module_all_stmts(stmt.orelse, rel_path, mod_bound, findings)
            _check_module_all_stmts(stmt.finalbody, rel_path, mod_bound, findings)
            for handler in stmt.handlers:
                _check_module_all_stmts(handler.body, rel_path, mod_bound, findings)


class _AstExtraChecker(ast.NodeVisitor):
    def __init__(
        self,
        rel_path: str,
        mod_bound: set[str],
        mod_star: bool,
        has_pep563: bool,
        check_f633: bool,
        check_f634: bool,
        check_ann: bool,
        findings: list[dict],
    ) -> None:
        self.rel_path = rel_path
        self.mod_bound = mod_bound
        self.mod_star = mod_star
        self.has_pep563 = has_pep563
        self.check_f633 = check_f633
        self.check_f634 = check_f634
        self.check_ann = check_ann
        self.findings = findings
        self.scopes: list[tuple[str, set[str]]] = [
            ("module", set(mod_bound) | MODULE_DUNDERS | BUILTINS)
        ]

    def _visible_for_annotation(self, extra: set[str] | None = None, include_top_class: bool = False) -> set[str]:
        visible: set[str] = set()
        last_idx = len(self.scopes) - 1
        for idx, (kind, names) in enumerate(self.scopes):
            if kind != "class" or (include_top_class and idx == last_idx):
                visible |= names
        if extra:
            visible |= extra
        return visible

    def _is_shadowed_print(self) -> bool:
        if "print" in self.mod_bound:
            return True
        for kind, names in self.scopes[1:]:
            if "print" in names:
                return True
        return False

    def visit_BinOp(self, node: ast.BinOp) -> None:
        if (
            self.check_f633
            and isinstance(node.op, ast.RShift)
            and isinstance(node.left, ast.Name)
            and node.left.id == "print"
            and not self._is_shadowed_print()
        ):
            self.findings.append({
                "rule": "P4",
                "file": self.rel_path,
                "line": node.lineno,
                "message": "use of '>>' is invalid with 'print' function",
            })
        self.generic_visit(node)

    def visit_If(self, node: ast.If) -> None:
        if self.check_f634 and isinstance(node.test, ast.Tuple) and len(node.test.elts) > 0:
            self.findings.append({
                "rule": "P4",
                "file": self.rel_path,
                "line": node.test.lineno,
                "message": "if test is a non-empty tuple, which is always true",
            })
        self.generic_visit(node)

    def visit_AnnAssign(self, node: ast.AnnAssign) -> None:
        if self.check_ann:
            top_kind = self.scopes[-1][0]
            if top_kind != "func" or not self.has_pep563:
                visible = self._visible_for_annotation(include_top_class=(top_kind == "class"))
                _check_annotation_expr(
                    node.annotation,
                    visible,
                    self.mod_star,
                    self.rel_path,
                    self.findings,
                    deferred=self.has_pep563,
                )
            else:
                visible = self._visible_for_annotation()
                _check_annotation_expr(
                    node.annotation,
                    visible,
                    self.mod_star,
                    self.rel_path,
                    self.findings,
                    deferred=True,
                )
        if node.value is not None:
            self.visit(node.value)

    def visit_ClassDef(self, node: ast.ClassDef) -> None:
        for dec in node.decorator_list:
            self.visit(dec)
        for base in node.bases:
            self.visit(base)
        for kw in node.keywords:
            self.visit(kw.value)
        class_names: set[str] = set(CLASS_DUNDERS) | _type_param_names(node)
        _collect_scope_bindings(node.body, class_names)
        self.scopes.append(("class", class_names))
        for stmt in node.body:
            self.visit(stmt)
        self.scopes.pop()

    def _visit_func(self, node: ast.FunctionDef | ast.AsyncFunctionDef) -> None:
        for dec in node.decorator_list:
            self.visit(dec)
        for d in node.args.defaults:
            self.visit(d)
        for d in node.args.kw_defaults:
            if d is not None:
                self.visit(d)
        tp_names = _type_param_names(node)
        if self.check_ann:
            sig_visible = self._visible_for_annotation(
                extra=tp_names,
                include_top_class=(self.scopes[-1][0] == "class"),
            )
            all_args = (
                list(node.args.posonlyargs)
                + list(node.args.args)
                + list(node.args.kwonlyargs)
            )
            if node.args.vararg is not None:
                all_args.append(node.args.vararg)
            if node.args.kwarg is not None:
                all_args.append(node.args.kwarg)
            for arg in all_args:
                if arg.annotation is not None:
                    _check_annotation_expr(
                        arg.annotation,
                        sig_visible,
                        self.mod_star,
                        self.rel_path,
                        self.findings,
                        deferred=self.has_pep563,
                    )
            if node.returns is not None:
                _check_annotation_expr(
                    node.returns,
                    sig_visible,
                    self.mod_star,
                    self.rel_path,
                    self.findings,
                    deferred=self.has_pep563,
                )
        fn_names: set[str] = set(tp_names)
        for arg in node.args.posonlyargs:
            fn_names.add(arg.arg)
        for arg in node.args.args:
            fn_names.add(arg.arg)
        for arg in node.args.kwonlyargs:
            fn_names.add(arg.arg)
        if node.args.vararg is not None:
            fn_names.add(node.args.vararg.arg)
        if node.args.kwarg is not None:
            fn_names.add(node.args.kwarg.arg)
        _collect_scope_bindings(node.body, fn_names)
        self.scopes.append(("func", fn_names))
        for stmt in node.body:
            self.visit(stmt)
        self.scopes.pop()

    def visit_FunctionDef(self, node: ast.FunctionDef) -> None:
        self._visit_func(node)

    def visit_AsyncFunctionDef(self, node: ast.AsyncFunctionDef) -> None:
        self._visit_func(node)


def _check_ast_extras(
    source: str | bytes,
    rel_path: str,
    co: types.CodeType,
    mod_bound: set[str],
    mod_star: bool,
    findings: list[dict],
) -> None:
    raw = source.encode("utf-8") if isinstance(source, str) else source
    has_pep563 = bool(co.co_flags & FUTURE_ANNOTATIONS)
    check_f633 = b"print" in raw and b">>" in raw
    check_f634 = bool(IF_TUPLE_RE.search(raw))
    check_f822 = (not mod_star) and (b"__all__" in raw)
    check_ann = has_pep563 or (
        _code_has_annotations(co) and (b'"' in raw or b"'" in raw)
    )
    if not (check_f633 or check_f634 or check_f822 or check_ann):
        return
    try:
        tree = ast.parse(source, filename=rel_path)
    except SyntaxError:
        return
    if check_f822:
        _check_module_all_stmts(tree.body, rel_path, mod_bound, findings)
    if check_f633 or check_f634 or check_ann:
        _AstExtraChecker(
            rel_path,
            mod_bound,
            mod_star,
            has_pep563,
            check_f633,
            check_f634,
            check_ann,
            findings,
        ).visit(tree)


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
    _check_ast_extras(source, rel_path, co, mod_bound, mod_star, findings)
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
