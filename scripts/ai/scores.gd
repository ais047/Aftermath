class_name Scores
## Every action's score, in one ladder: UnitBrain runs the highest, so the order
## here is the order in which things win. Read it top to bottom as "this beats
## everything below it". Actions score one of these or 0; a few scale theirs
## (MedicAction, PanicAction), and the table says from what.
##
## Bands:
## - **Above 1.9: can't act.** Held, down, stunned. Nothing below gets a look
##   in (AIAction.Needs.ACT keeps the rest from being asked at all).
## - **1.0 to 1.9: reflexes.** Things done before thinking: ducking a flash,
##   going for a gun, panic, grabbing someone, getting out of sight to reload.
## - **0.9: the fight.** Shooting whoever is in sight, and what's as urgent.
## - **0.5 to 0.9: the job.** Plans, arrests, CQB tasks, orders.
## - **Below 0.5: when there's nothing else.** Wandering, hiding, standing.

# --- Can't act ------------------------------------------------------------------
const HELD := 2.5
const DOWNED := 2.2
const STUNNED := 2.0

# --- Reflexes -------------------------------------------------------------------
## Saw a flash coming and knew it: turn away and get down.
const FLASH_REACT := 1.95
## A surrendered man sees his chance to go back for his gun.
const REARM := 1.6
## A surrendered guard stays on his knees (PanicAction).
const KNEEL := 1.5
## Pulls a hidden gun.
const DRAW := 1.3
## Pinned or broken, or giving up (PanicAction).
const PANIC := 1.25
## Grabbing (and, +GRAPPLE_HOLDING, holding) someone in reach.
const GRAPPLE := 1.05
const GRAPPLE_HOLDING := 0.05
## Out of sight while the gun is down.
const TAKE_COVER := 1.0

# --- The fight ------------------------------------------------------------------
## A plan that moves while shooting (falling back, into cover), a fugitive who
## has been challenged or given up, a medic to someone down: all as urgent as
## shooting, so the brain's second thoughts don't hold them back (URGENT).
const PLAN_MOVING := 0.95
const FUGITIVE := 0.95
const MEDIC_DOWN := 0.95
## A teammate has hold of a man (GrappleAction) close by: cuff him rather
## than shoot into the clinch (CuffHeldAction).
const CUFF_HELD := 0.92
const ENGAGE := 0.9
## Switching back to something just dropped needs a clear lead below this
## (UnitBrain.SECOND_THOUGHTS); from here up it's urgent and doesn't.
const URGENT := 0.9
const SUPPRESS := 0.88

# --- The job --------------------------------------------------------------------
const APPREHEND := 0.8
const PLAN := 0.75
const CQB_TASK := 0.7
const SLIP_AWAY := 0.65
## Field aid on a teammate (×0.9 for a light bleeder: MedicAction).
const FIELD_AID := 0.62
## A medic to someone hurt but on his feet.
const MEDIC_HURT := 0.6
## Shot through the hip, nobody in sight: drags himself to a teammate (CrawlAction).
const CRAWL := 0.58
## Hostiles go after an unseen contact.
const INVESTIGATE_HOSTILE := 0.6
const GET_ANGLE := 0.56
const DEAD_CHECK := 0.55
const ORDER := 0.5

# --- When there's nothing else --------------------------------------------------
## Operators go to an unseen contact on their own when lives are at stake
## (Posture.move_to_contact); otherwise at INVESTIGATE, under any order.
const INVESTIGATE_TO_CONTACT := 0.45
const SUSPECT_AID := 0.45
const INVESTIGATE := 0.3
const RAMPAGE := 0.3
## A trained man with nothing to do goes where he best covers the team.
const COVER_TEAM := 0.2
## A fugitive nobody has challenged yet, hiding where he is.
const FUGITIVE_HIDING := 0.15
const HOLD := 0.1
