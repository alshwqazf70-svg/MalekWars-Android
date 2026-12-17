class_name NodeHarvestJob
extends RefCounted

## The king's harvest job as an explicit little state machine.
##
## The kingdom screen used to keep the running harvest in an anonymous
## dictionary: any code path that forgot to clear it kept the timer alive, so a
## king who had already walked away could still be paid when the timer fired,
## and pressing a second action could drain energy twice. The machine below owns
## the single legal transition set, a monotonic order version and the full list
## of checks that must still hold at payout time. KingdomController only reads
## the world and feeds the answers in, which keeps the rules testable headless.

enum State { IDLE, MOVING, READY, HARVESTING, CANCELLED, COMPLETED }

const STATE_NAMES := {
	State.IDLE: "idle",
	State.MOVING: "moving",
	State.READY: "ready",
	State.HARVESTING: "harvesting",
	State.CANCELLED: "cancelled",
	State.COMPLETED: "completed",
}

# Why a job stopped. The controller maps these onto the Arabic toasts.
const REASON_RETARGET := "retarget"
const REASON_LEFT_SITE := "left_site"
const REASON_DEPLETED := "depleted"
const REASON_MISSING := "missing_node"
const REASON_TIRED := "tired"
const REASON_STORAGE := "storage_full"
const REASON_STALE := "stale_order"
const REASON_NEWER_ORDER := "newer_order"

var state: int = State.IDLE
var node_id := ""
var kind := ""
var resource := ""
var work := 0.0
var finish_at := 0.0
# Order version captured when the swing started. A newer order or a cancel
# bumps the controller's counter, so a late timer can never pay for old work.
var order_version := 0
var cancel_reason := ""


func state_name() -> String:
	return str(STATE_NAMES.get(state, "idle"))


func is_running() -> bool:
	return state == State.HARVESTING


func is_moving() -> bool:
	return state == State.MOVING


## A new order always invalidates whatever was running before it starts.
func order_to(id: String, version: int) -> void:
	node_id = id
	kind = ""
	resource = ""
	work = 0.0
	finish_at = 0.0
	order_version = version
	cancel_reason = ""
	state = State.MOVING


## The king reached the node he was sent to.
func arrive(id: String) -> bool:
	if state != State.MOVING or str(node_id) != str(id):
		return false
	state = State.READY
	return true


## Called when the king stands beside the node and the player presses the verb.
## Works from READY (walked there) or MOVING (he was already standing there).
func make_ready(id: String, version: int) -> bool:
	if str(node_id) != str(id):
		order_to(id, version)
	if state == State.MOVING or state == State.CANCELLED or state == State.COMPLETED:
		state = State.READY
		return true
	return state == State.READY


func begin(id: String, node_kind: String, res: String, now: float, duration: float,
		version: int) -> bool:
	if state != State.READY or str(node_id) != str(id):
		return false
	kind = node_kind
	resource = res
	work = maxf(0.2, duration)
	finish_at = now + work
	order_version = version
	cancel_reason = ""
	state = State.HARVESTING
	return true


## Progress in 0..1 for the world-space bar.
func progress(now: float) -> float:
	if state != State.HARVESTING or work <= 0.0:
		return 0.0
	return clampf(1.0 - maxf(0.0, finish_at - now) / work, 0.0, 1.0)


func is_due(now: float) -> bool:
	return state == State.HARVESTING and now >= finish_at


## Empty string means "pay out now"; anything else is the reason it must not.
## `ctx` carries what the controller just observed in the world:
##   order_version, node_exists, node_full, adjacent, newer_order,
##   energy_ok, storage_ok
func check_finish(now: float, ctx: Dictionary) -> String:
	if state != State.HARVESTING:
		return REASON_STALE
	if int(ctx.get("order_version", -1)) != order_version:
		return REASON_STALE
	if not bool(ctx.get("node_exists", false)):
		return REASON_MISSING
	if not bool(ctx.get("node_full", false)):
		return REASON_DEPLETED
	if bool(ctx.get("newer_order", false)):
		return REASON_NEWER_ORDER
	if not bool(ctx.get("adjacent", false)):
		return REASON_LEFT_SITE
	if now < finish_at:
		return "early"
	if not bool(ctx.get("energy_ok", true)):
		return REASON_TIRED
	if not bool(ctx.get("storage_ok", true)):
		return REASON_STORAGE
	return ""


## Consume the job at payout time: the state leaves HARVESTING before the
## controller touches any resource, so the same tick cannot pay twice.
func claim() -> Dictionary:
	if state != State.HARVESTING:
		return {}
	var claimed := {
		"node_id": node_id,
		"kind": kind,
		"res": resource,
		"amount_hint": work,
		"order_version": order_version,
	}
	state = State.COMPLETED
	finish_at = 0.0
	work = 0.0
	return claimed


## The one call the controller makes at payout time: validate, then consume.
## Returns {"ok": bool, "reason": String, "job": Dictionary}. A job can only be
## settled once, so the caller cannot pay the same swing twice.
func settle(now: float, ctx: Dictionary) -> Dictionary:
	var reason := check_finish(now, ctx)
	if reason != "":
		return {"ok": false, "reason": reason, "job": {}}
	var job := claim()
	if job.is_empty():
		return {"ok": false, "reason": REASON_STALE, "job": {}}
	return {"ok": true, "reason": "", "job": job}


## Abort for any reason. Returns true when something was actually cancelled.
func cancel(reason := REASON_RETARGET) -> bool:
	var was_active := state == State.MOVING or state == State.READY or state == State.HARVESTING
	state = State.CANCELLED
	cancel_reason = reason
	work = 0.0
	finish_at = 0.0
	return was_active


func reset() -> void:
	state = State.IDLE
	node_id = ""
	kind = ""
	resource = ""
	work = 0.0
	finish_at = 0.0
	cancel_reason = ""
