class_name Grading
extends RefCounted
## Turns a finished job into wax seals (1 to 5).
##
## Based on the three things the grade screen shows: how much was restored,
## how many pieces were lost for good, and the time taken against the target.
## First-pass weights, to be tuned in playtests.

const WEIGHT_RESTORED := 0.2
const WEIGHT_LOST := 0.5
const WEIGHT_TIME := 0.3
## Lost pieces at which that part of the grade reaches zero, per 10 m² of ceiling.
const LOST_PIECES_TOLERANCE_PER_10_M2 := 2.0


static func seals(restored_share: float, lost_pieces: int, minutes_taken: float,
		target_minutes: float, area_m2: float) -> int:
	var restored := clampf(restored_share, 0.0, 1.0)
	var tolerance := maxf(area_m2 / 10.0 * LOST_PIECES_TOLERANCE_PER_10_M2, 1.0)
	var lost := clampf(1.0 - float(lost_pieces) / tolerance, 0.0, 1.0)
	var time := clampf(target_minutes / maxf(minutes_taken, 0.01), 0.0, 1.0)
	var score := WEIGHT_RESTORED * restored + WEIGHT_LOST * lost + WEIGHT_TIME * time
	return clampi(int(round(score * 5.0)), 1, 5)
