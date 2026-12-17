-------------------------- MODULE EconomyTransaction --------------------------
(* Scrapkeep's stage economy, Moss's workshop, Fabricators ingot/press loops,
   TradePockets contracts (Double Shift overtime contract & Scrap Auction),
   retry-rewind checkpointing, and entrance-document round-trips:
   - sketches/core-loop/src/core/run_state.gd (cogs, scrap, mass, parts, bonus_cores,
     carried_core, scrap_ingots, trade_contracts, snapshot, restore,
     to_entrance_doc, validate_entrance_doc, from_entrance_doc)
   - sketches/core-loop/src/build/shop.gd (_stock_stage, rewind_stage, buy, sell,
     reroll, weigh, stow_core, scrap_to_ingot, press_duplicate, buy_tri_terminal,
     audit_reroll)
   - sketches/core-loop/src/build/fabricators.gd (scrap_part, press_part, ingots_to_doc, ingots_from_doc)
   - sketches/core-loop/src/world/trade_pockets.gd (contract_status,
     sign_overtime_contract, settle_overtime_contract, bid_salvage_auction,
     contracts_to_doc, contracts_from_doc, validate_contracts_doc)

   Bounded multi-currency model checking six invariants:
     1. NonNegativeBalances: cogs, scrap, parts, ingots, cores >= 0; carriedCore in 0..1.
     2. NoInfiniteArbitrage: within any stage, no buy/sell, weigh, or scrap/press loop
        can increase total potential wealth above stageStartWealth + stageExternalGain.
     3. ContractAtMostOnce: overtime contract settles at most once (and only if signed),
        and salvage auction spends at most once per stage attempt.
     4. RewindRestoresContracts: RunState.restore() restores exact trade contract state
        from the stage snapshot (closes Bug A rewind leak).
     5. RewindRestoresRng: Shop.rewind_stage() restores both _rng and auxiliary RNG
        streams (_cons_rng, _tri_rng, _press_rng) so retry replays deterministically
        (closes Bug B RNG divergence).
     6. EntranceDocRoundTrip: to_entrance_doc -> from_entrance_doc preserves live
        contract state faithfully (closes Bug A serialization drop). *)

EXTENDS Integers

CONSTANTS
  MaxStage,              \* stages explored (2)
  MaxCogs,               \* cog wallet bound (5)
  MaxScrap,              \* scrap/mass bound (2)
  MaxParts,              \* held parts + ingots bound (2)
  MaxCores,              \* bonus cores bound (1)
  MaxRng,                \* RNG stream step bound (1)
  CheckAfford,           \* RunState.spend_cogs rejects amount > cogs
  SellLessThanBuy,       \* Shop.sell_quote pays strictly less than buy price (sell_share = 0.5)
  SettleOnceGuard,       \* TradePockets.settle_overtime_contract refuses already_settled
  ContractRewind,        \* RunState.snapshot/restore captures & restores trade_contracts (Bug A)
  RngRewind,             \* Shop._stage_stocks/rewind_stage saves & restores aux RNGs (Bug B)
  DocPreservesContracts  \* RunState entrance doc serializes & restores trade_contracts (Bug A)

BuyPrice == 2
SellPrice == IF SellLessThanBuy THEN 1 ELSE 3
RerollPrice == 1
WeighScrap == 2
WeighCogs == 1
AuctionBid == 2
OvertimePayout == 2

Potential(c, s, p, i) == c + s + (p + i) * BuyPrice

VARIABLES
  stage,              \* 1..MaxStage
  cogs,               \* -BuyPrice..MaxCogs (negative only reachable when CheckAfford=FALSE)
  scrap,              \* 0..MaxScrap
  parts,              \* 0..MaxParts
  ingots,             \* 0..MaxParts
  cores,              \* 0..MaxCores
  carriedCore,        \* 0..1
  inShop,             \* BOOLEAN
  shelfSold,          \* BOOLEAN
  rerollsLeft,        \* 0..1
  triClosed,          \* BOOLEAN
  shopRng,            \* 0..MaxRng (_rng state)
  auxRng,             \* 0..MaxRng (_cons_rng / _tri_rng / _press_rng state)
  stockSaved,         \* BOOLEAN (Shop._stage_stocks[stage] exists)
  stockShopRng,       \* 0..MaxRng
  stockAuxRng,        \* 0..MaxRng
  overtimeSigned,     \* BOOLEAN
  overtimeSettled,    \* BOOLEAN
  auctionSpent,       \* BOOLEAN
  overtimePaidCount,  \* 0..2 (per stage attempt)
  auctionCount,       \* 0..2 (per stage attempt)
  snap,               \* RunState._snapshot record
  docUsed,            \* 0..2 (0 = none, 1 = saved & awaiting Continue load, 2 = loaded)
  doc,                \* serialized entrance doc record (only populated while docUsed = 1)
  docTruth,           \* ghost: true contract flags at SaveEntranceDoc time (cleared after check)
  stageStartWealth,   \* ghost: Potential at stage/doc start
  stageExternalGain,  \* ghost: legitimate external wealth added in this stage
  last

vars == <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
          inShop, shelfSold, rerollsLeft, triClosed,
          shopRng, auxRng, stockSaved, stockShopRng, stockAuxRng,
          overtimeSigned, overtimeSettled, auctionSpent,
          overtimePaidCount, auctionCount,
          snap, docUsed, doc, docTruth,
          stageStartWealth, stageExternalGain, last>>

MakeSnap(st, c, sc, p, ing, co, cc, os, oset, asp, opc, ac, sw, sg) ==
  [stage |-> st, cogs |-> c, scrap |-> sc, parts |-> p, ingots |-> ing,
   cores |-> co, carriedCore |-> cc,
   overtimeSigned |-> os, overtimeSettled |-> oset, auctionSpent |-> asp,
   overtimePaidCount |-> opc, auctionCount |-> ac,
   stageStartWealth |-> sw, stageExternalGain |-> sg]

EmptyDoc ==
  [stage |-> 1, cogs |-> 0, scrap |-> 0, parts |-> 0, ingots |-> 0,
   cores |-> 0, overtimeSigned |-> FALSE, overtimeSettled |-> FALSE,
   auctionSpent |-> FALSE]

EmptyTruth ==
  [overtimeSigned |-> FALSE, overtimeSettled |-> FALSE, auctionSpent |-> FALSE]

InPlay == docUsed # 1

Init ==
  /\ stage = 1
  /\ cogs = 2
  /\ scrap = 2
  /\ parts = 1
  /\ ingots = 0
  /\ cores = 1
  /\ carriedCore = 0
  /\ inShop = FALSE
  /\ shelfSold = FALSE
  /\ rerollsLeft = 1
  /\ triClosed = FALSE
  /\ shopRng = 0
  /\ auxRng = 0
  /\ stockSaved = FALSE
  /\ stockShopRng = 0
  /\ stockAuxRng = 0
  /\ overtimeSigned = FALSE
  /\ overtimeSettled = FALSE
  /\ auctionSpent = FALSE
  /\ overtimePaidCount = 0
  /\ auctionCount = 0
  /\ snap = MakeSnap(1, 2, 2, 1, 0, 1, 0, FALSE, FALSE, FALSE, 0, 0,
                     Potential(2, 2, 1, 0), 0)
  /\ docUsed = 0
  /\ doc = EmptyDoc
  /\ docTruth = EmptyTruth
  /\ stageStartWealth = Potential(2, 2, 1, 0)
  /\ stageExternalGain = 0
  /\ last = "Init"

\* Shop.enter(): first visit on a stage stocks the shelf and snapshots RNG states in _stage_stocks.
EnterShop ==
  /\ InPlay /\ ~inShop
  /\ inShop' = TRUE
  /\ IF ~stockSaved
       THEN /\ stockSaved' = TRUE
            /\ stockShopRng' = shopRng
            /\ stockAuxRng' = auxRng
            /\ shelfSold' = FALSE
            /\ rerollsLeft' = 1
            /\ triClosed' = FALSE
       ELSE UNCHANGED <<stockSaved, stockShopRng, stockAuxRng, shelfSold, rerollsLeft, triClosed>>
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
                 shopRng, auxRng, overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

LeaveShop ==
  /\ InPlay /\ inShop
  /\ inShop' = FALSE
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
                 shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.buy(): spend BuyPrice cogs to add 1 part; mark shelf slot sold.
BuyShelf ==
  /\ InPlay /\ inShop /\ ~shelfSold /\ parts + ingots < MaxParts
  /\ (CheckAfford => cogs >= BuyPrice)
  /\ cogs - BuyPrice >= -BuyPrice
  /\ cogs' = cogs - BuyPrice
  /\ parts' = parts + 1
  /\ shelfSold' = TRUE
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, ingots, cores, carriedCore,
                 inShop, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.sell(): remove 1 part for SellPrice cogs (SellPrice < BuyPrice when SellLessThanBuy=TRUE).
SellPart ==
  /\ InPlay /\ inShop /\ parts > 0 /\ cogs + SellPrice <= MaxCogs
  /\ parts' = parts - 1
  /\ cogs' = cogs + SellPrice
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.reroll(): spend RerollPrice cogs, consume rerollsLeft, advance _rng, restock shelf.
RerollShelf ==
  /\ InPlay /\ inShop /\ rerollsLeft > 0 /\ cogs >= RerollPrice /\ shopRng < MaxRng
  /\ cogs' = cogs - RerollPrice
  /\ rerollsLeft' = rerollsLeft - 1
  /\ shelfSold' = FALSE
  /\ shopRng' = shopRng + 1
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, parts, ingots, cores, carriedCore,
                 inShop, triClosed, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.weigh(): convert WeighScrap mass/scrap into WeighCogs cogs (WeighCogs <= WeighScrap).
WeighMass ==
  /\ InPlay /\ inShop /\ scrap >= WeighScrap /\ cogs + WeighCogs <= MaxCogs
  /\ scrap' = scrap - WeighScrap
  /\ cogs' = cogs + WeighCogs
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, parts, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.stow_core(): stow 1 bonus core on companion for next stage.
StowCore ==
  /\ InPlay /\ inShop /\ carriedCore = 0 /\ cores > 0
  /\ cores' = cores - 1
  /\ carriedCore' = 1
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.scrap_to_ingot(): convert 1 part into 1 scrap ingot (conserves parts + ingots).
ScrapToIngot ==
  /\ InPlay /\ inShop /\ parts > 0 /\ ingots < MaxParts
  /\ parts' = parts - 1
  /\ ingots' = ingots + 1
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.press_duplicate(): either spend 1 ingot (+1 part) or sacrifice 1 fuel part via _press_rng (auxRng).
PressDuplicate ==
  /\ InPlay /\ inShop /\ (ingots > 0 \/ parts >= 2)
  /\ IF ingots > 0
       THEN /\ ingots' = ingots - 1
            /\ parts' = parts + 1
            /\ UNCHANGED auxRng
       ELSE /\ auxRng < MaxRng
            /\ auxRng' = auxRng + 1
            /\ UNCHANGED <<parts, ingots>>
  /\ docTruth' = EmptyTruth
  /\ last' = "PressDuplicate"
  /\ UNCHANGED <<stage, cogs, scrap, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.buy_tri_terminal(): one-shot pick per stage, locks terminal.
BuyTriTerminal ==
  /\ InPlay /\ inShop /\ ~triClosed /\ parts + ingots < MaxParts
  /\ cogs >= BuyPrice
  /\ cogs' = cogs - BuyPrice
  /\ parts' = parts + 1
  /\ triClosed' = TRUE
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* Shop.audit_reroll(): rerolls shelf using _tri_rng (auxRng) at 0 cog cost.
AuditReroll ==
  /\ InPlay /\ inShop /\ auxRng < MaxRng
  /\ auxRng' = auxRng + 1
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap, docUsed, doc,
                 stageStartWealth, stageExternalGain>>

\* TradePockets.sign_overtime_contract(): sign Double Shift once per stage.
SignOvertime ==
  /\ InPlay /\ ~overtimeSigned
  /\ overtimeSigned' = TRUE
  /\ overtimeSettled' = FALSE
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 auctionSpent, overtimePaidCount, auctionCount,
                 snap, docUsed, doc, stageStartWealth, stageExternalGain>>

\* TradePockets.settle_overtime_contract(): settle signed Double Shift (win payout + core).
SettleOvertime ==
  /\ InPlay /\ overtimeSigned
  /\ (SettleOnceGuard => ~overtimeSettled)
  /\ overtimePaidCount < 2
  /\ cogs + OvertimePayout <= MaxCogs
  /\ overtimeSettled' = TRUE
  /\ overtimePaidCount' = overtimePaidCount + 1
  /\ cogs' = cogs + OvertimePayout
  /\ cores' = IF cores < MaxCores THEN cores + 1 ELSE cores
  /\ stageExternalGain' = stageExternalGain + OvertimePayout
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, parts, ingots, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, auctionSpent, auctionCount,
                 snap, docUsed, doc, stageStartWealth>>

\* TradePockets.bid_salvage_auction(): once-per-stage cog bid for a part.
BidAuction ==
  /\ InPlay /\ ~auctionSpent /\ auctionCount < 2 /\ parts + ingots < MaxParts
  /\ cogs >= AuctionBid
  /\ cogs' = cogs - AuctionBid
  /\ parts' = parts + 1
  /\ auctionSpent' = TRUE
  /\ auctionCount' = auctionCount + 1
  /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<stage, scrap, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, overtimePaidCount,
                 snap, docUsed, doc, stageStartWealth, stageExternalGain>>

\* RunState.restore() + Shop.rewind_stage(): retry current stage from stage-start snapshot.
RetryRewind ==
  /\ InPlay
  /\ stage' = snap.stage
  /\ cogs' = snap.cogs
  /\ scrap' = snap.scrap
  /\ parts' = snap.parts
  /\ ingots' = snap.ingots
  /\ cores' = snap.cores
  /\ carriedCore' = snap.carriedCore
  /\ inShop' = FALSE
  /\ shelfSold' = FALSE
  /\ rerollsLeft' = 1
  /\ triClosed' = FALSE
  /\ IF stockSaved
       THEN /\ shopRng' = stockShopRng
            /\ auxRng' = IF RngRewind THEN stockAuxRng ELSE auxRng
       ELSE UNCHANGED <<shopRng, auxRng>>
  /\ IF ContractRewind
       THEN /\ overtimeSigned' = snap.overtimeSigned
            /\ overtimeSettled' = snap.overtimeSettled
            /\ auctionSpent' = snap.auctionSpent
            /\ overtimePaidCount' = snap.overtimePaidCount
            /\ auctionCount' = snap.auctionCount
       ELSE UNCHANGED <<overtimeSigned, overtimeSettled, auctionSpent,
                        overtimePaidCount, auctionCount>>
  /\ stageStartWealth' = snap.stageStartWealth
  /\ stageExternalGain' = snap.stageExternalGain
  /\ docTruth' = EmptyTruth
  /\ last' = "RetryRewind"
  /\ UNCHANGED <<stockSaved, stockShopRng, stockAuxRng, snap, docUsed, doc>>

\* RunState.to_entrance_doc(): serialize live economy + trade_contracts at quit (once per behavior).
SaveEntranceDoc ==
  /\ docUsed = 0 /\ ~inShop /\ cogs >= 0
  /\ docUsed' = 1
  /\ doc' = [stage |-> stage, cogs |-> cogs, scrap |-> scrap, parts |-> parts,
             ingots |-> ingots, cores |-> cores,
             overtimeSigned |-> IF DocPreservesContracts THEN overtimeSigned ELSE FALSE,
             overtimeSettled |-> IF DocPreservesContracts THEN overtimeSettled ELSE FALSE,
             auctionSpent |-> IF DocPreservesContracts THEN auctionSpent ELSE FALSE]
  /\ docTruth' = [overtimeSigned |-> overtimeSigned,
                  overtimeSettled |-> overtimeSettled,
                  auctionSpent |-> auctionSpent]
  /\ last' = "Step"
  /\ UNCHANGED <<stage, cogs, scrap, parts, ingots, cores, carriedCore,
                 inShop, shelfSold, rerollsLeft, triClosed, shopRng, auxRng,
                 stockSaved, stockShopRng, stockAuxRng,
                 overtimeSigned, overtimeSettled, auctionSpent,
                 overtimePaidCount, auctionCount, snap,
                 stageStartWealth, stageExternalGain>>

\* RunState.from_entrance_doc(): reload run from entrance doc on Continue and re-snapshot.
LoadEntranceDoc ==
  /\ docUsed = 1
  /\ docUsed' = 2
  /\ stage' = doc.stage
  /\ cogs' = doc.cogs
  /\ scrap' = doc.scrap
  /\ parts' = doc.parts
  /\ ingots' = doc.ingots
  /\ cores' = doc.cores
  /\ carriedCore' = 0
  /\ inShop' = FALSE
  /\ shelfSold' = FALSE
  /\ rerollsLeft' = 1
  /\ triClosed' = FALSE
  /\ stockSaved' = FALSE
  /\ shopRng' = 0
  /\ auxRng' = 0
  /\ stockShopRng' = 0
  /\ stockAuxRng' = 0
  /\ overtimeSigned' = doc.overtimeSigned
  /\ overtimeSettled' = doc.overtimeSettled
  /\ auctionSpent' = doc.auctionSpent
  /\ overtimePaidCount' = IF doc.overtimeSettled THEN 1 ELSE 0
  /\ auctionCount' = IF doc.auctionSpent THEN 1 ELSE 0
  /\ LET w == Potential(doc.cogs, doc.scrap, doc.parts, doc.ingots) IN
     /\ stageStartWealth' = w
     /\ stageExternalGain' = 0
     /\ snap' = MakeSnap(doc.stage, doc.cogs, doc.scrap, doc.parts, doc.ingots,
                         doc.cores, 0, doc.overtimeSigned, doc.overtimeSettled,
                         doc.auctionSpent, IF doc.overtimeSettled THEN 1 ELSE 0,
                         IF doc.auctionSpent THEN 1 ELSE 0, w, 0)
  /\ doc' = EmptyDoc
  /\ last' = "LoadEntranceDoc"
  /\ UNCHANGED docTruth

\* RunState.enter_stage(stage + 1): advance stage, deliver carried core, reset per-stage contracts & shop stock.
AdvanceStage ==
  /\ InPlay /\ ~inShop /\ stage < MaxStage /\ cogs >= 0
  /\ LET nextStage == stage + 1
         nextCores == carriedCore
         w == Potential(cogs, scrap, parts, ingots) IN
     /\ stage' = nextStage
     /\ cores' = nextCores
     /\ carriedCore' = 0
     /\ shelfSold' = FALSE
     /\ rerollsLeft' = 1
     /\ triClosed' = FALSE
     /\ stockSaved' = FALSE
     /\ shopRng' = 0
     /\ auxRng' = 0
     /\ stockShopRng' = 0
     /\ stockAuxRng' = 0
     /\ overtimeSigned' = FALSE
     /\ overtimeSettled' = FALSE
     /\ auctionSpent' = FALSE
     /\ overtimePaidCount' = 0
     /\ auctionCount' = 0
     /\ stageStartWealth' = w
     /\ stageExternalGain' = 0
     /\ snap' = MakeSnap(nextStage, cogs, scrap, parts, ingots, nextCores, 0,
                         FALSE, FALSE, FALSE, 0, 0, w, 0)
     /\ doc' = EmptyDoc
     /\ docTruth' = EmptyTruth
  /\ last' = "Step"
  /\ UNCHANGED <<cogs, scrap, parts, ingots, inShop, docUsed>>

Done == UNCHANGED vars

Next ==
  \/ EnterShop \/ LeaveShop \/ BuyShelf \/ SellPart \/ RerollShelf
  \/ WeighMass \/ StowCore \/ ScrapToIngot \/ PressDuplicate
  \/ BuyTriTerminal \/ AuditReroll
  \/ SignOvertime \/ SettleOvertime \/ BidAuction
  \/ RetryRewind \/ SaveEntranceDoc \/ LoadEntranceDoc \/ AdvanceStage \/ Done

Spec == Init /\ [][Next]_vars

TypeOK ==
  /\ stage \in 1..MaxStage
  /\ cogs \in (-BuyPrice)..MaxCogs
  /\ scrap \in 0..MaxScrap
  /\ parts \in 0..MaxParts
  /\ ingots \in 0..MaxParts
  /\ cores \in 0..MaxCores
  /\ carriedCore \in {0, 1}
  /\ {inShop, shelfSold, triClosed, stockSaved, overtimeSigned, overtimeSettled,
      auctionSpent} \subseteq BOOLEAN
  /\ rerollsLeft \in {0, 1}
  /\ {shopRng, auxRng, stockShopRng, stockAuxRng} \subseteq 0..MaxRng
  /\ overtimePaidCount \in 0..2
  /\ auctionCount \in 0..2
  /\ docUsed \in 0..2

(* Six safety invariants. *)

NonNegativeBalances ==
  /\ cogs >= 0
  /\ scrap >= 0
  /\ parts >= 0
  /\ ingots >= 0
  /\ cores >= 0
  /\ carriedCore \in {0, 1}

NoInfiniteArbitrage ==
  Potential(cogs, scrap, parts, ingots) <= stageStartWealth + stageExternalGain

ContractAtMostOnce ==
  /\ overtimePaidCount <= 1
  /\ auctionCount <= 1
  /\ (overtimeSettled => overtimeSigned)

RewindRestoresContracts ==
  last = "RetryRewind" =>
    /\ overtimeSigned = snap.overtimeSigned
    /\ overtimeSettled = snap.overtimeSettled
    /\ auctionSpent = snap.auctionSpent

RewindRestoresRng ==
  (last = "RetryRewind" /\ stockSaved) =>
    /\ shopRng = stockShopRng
    /\ auxRng = stockAuxRng

EntranceDocRoundTrip ==
  last = "LoadEntranceDoc" =>
    /\ overtimeSigned = docTruth.overtimeSigned
    /\ overtimeSettled = docTruth.overtimeSettled
    /\ auctionSpent = docTruth.auctionSpent

(* Reachability probes (each says "never" and must be broken by TLC). *)
ProbeRewind == last # "RetryRewind"
ProbeEntranceLoad == ~(last = "LoadEntranceDoc" /\ overtimeSettled)
ProbePress == last # "PressDuplicate"
ProbeStageTwo == stage < MaxStage
=============================================================================
