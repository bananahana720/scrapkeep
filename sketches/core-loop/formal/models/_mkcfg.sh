# Shared TLC config writer sourced by formal/models/make-*-configs.sh and mkcfg.sh.
# Plain variables (no associative arrays) so macOS system bash 3.2 runs it; safe under `set -euo pipefail`.
#
# Caller declares `keys="K1 K2 ..."` and `c_<K>=<default>` for each key in `$keys`, then calls:
#   mkcfg_write <out_file> <invariants> <properties> [Key=VALUE ...]
# Optional caller settings:
#   MKCFG_CALLER     — error prefix for unknown constants (default: mkcfg)
#   MKCFG_SORT       — "1" to sort CONSTANTS keys (default), "0" to preserve $keys order
#   MKCFG_CONSTRAINT — if non-empty, emits `CONSTRAINT <value>` before INVARIANTS
mkcfg_write() {
  local out=$1 rules=$2 props=$3
  shift 3
  local caller=${MKCFG_CALLER:-mkcfg}
  local sort_keys=${MKCFG_SORT:-1}
  local constraint=${MKCFG_CONSTRAINT:-}
  local kv key v ordered
  for kv in "$@"; do
    key=${kv%%=*}
    case " $keys " in
      *" $key "*) printf -v "c_$key" '%s' "${kv#*=}" ;;
      *)
        echo "$caller: unknown constant $key" >&2
        exit 2
        ;;
    esac
  done
  if [ "$sort_keys" = "1" ]; then
    ordered=$(printf '%s\n' $keys | sort)
  else
    ordered=$keys
  fi
  {
    echo "SPECIFICATION Spec"
    echo "CONSTANTS"
    for key in $ordered; do
      v="c_$key"
      echo "  $key = ${!v}"
    done
    if [ -n "$constraint" ]; then
      echo "CONSTRAINT $constraint"
    fi
    echo "INVARIANTS TypeOK${rules:+ $rules}"
    if [ -n "$props" ] && [ "$props" != "-" ]; then
      echo "PROPERTIES $props"
    fi
  } > "$out"
}
