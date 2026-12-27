#!/bin/bash
# Rewrites every economy-*.cfg beside EconomyTransaction.tla.
# usage: make-economytransaction-configs.sh
# Each config line: name, invariants, then Constant=VALUE overrides.
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=_mkcfg.sh
. ./_mkcfg.sh
rm -f economy-*.cfg

ecfg() {
  local name=$1 rules=$2
  shift 2
  local keys="MaxStage MaxCogs MaxScrap MaxParts MaxCores MaxRng CheckAfford SellLessThanBuy SettleOnceGuard ContractRewind RngRewind DocPreservesContracts"
  local c_MaxStage=2 c_MaxCogs=5 c_MaxScrap=2 c_MaxParts=2 c_MaxCores=1 c_MaxRng=1
  local c_CheckAfford=TRUE c_SellLessThanBuy=TRUE c_SettleOnceGuard=TRUE
  local c_ContractRewind=TRUE c_RngRewind=TRUE c_DocPreservesContracts=TRUE
  MKCFG_CALLER=make-economytransaction-configs mkcfg_write "economy-$name.cfg" "$rules" "" "$@"
}

ALL_RULES="NonNegativeBalances NoInfiniteArbitrage ContractAtMostOnce RewindRestoresContracts RewindRestoresRng EntranceDocRoundTrip"

# Real code (all six invariants hold across bounded multi-currency + rewind + entrance-doc state space).
ecfg today "$ALL_RULES"

# Planted mutants (each disables one guard and must violate its exact named invariant).
ecfg broken-contract-rewind "$ALL_RULES" ContractRewind=FALSE
ecfg broken-rng-rewind "$ALL_RULES" RngRewind=FALSE
ecfg broken-negative-cogs "$ALL_RULES" CheckAfford=FALSE
ecfg broken-arbitrage "$ALL_RULES" SellLessThanBuy=FALSE
ecfg broken-double-settle "$ALL_RULES" SettleOnceGuard=FALSE
ecfg broken-entrance-doc "$ALL_RULES" DocPreservesContracts=FALSE

# Reachability probes (each must break, proving non-vacuous coverage).
ecfg reach-rewind "ProbeRewind"
ecfg reach-entrance-load "ProbeEntranceLoad"
ecfg reach-press "ProbePress"
ecfg reach-stage-two "ProbeStageTwo"
