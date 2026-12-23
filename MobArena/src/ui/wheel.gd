extends Control
## Reward multiplier: a pointer sweeps the bar; stopping it picks the multiplier.

const UIKit := preload("res://src/ui/ui_kit.gd")
const SEGMENTS := [2, 3, 4, 3, 2]
const COLORS := {2: Color(0.16, 0.55, 0.98), 3: Color(0.16, 0.72, 0.4), 4: Color(1.0, 0.66, 0.1)}

var reward := 0
var _phase := 0.0
var _stopped := false
var _button: Button

func setup(p_reward: int) -> void:
	reward = p_reward
	custom_minimum_size = Vector2(500, 190)
	_button = UIKit.button(Loc.t("spin"), UIKit.GOLD.darkened(0.2), 30, Vector2(500, 90))
	_button.position = Vector2(0, 92)
	_button.pressed.connect(stop)
	add_child(_button)

## Position of the pointer along the bar, 0..1.
func pointer() -> float:
	return 0.5 - 0.5 * cos(_phase)

func multiplier() -> int:
	return SEGMENTS[clampi(int(pointer() * SEGMENTS.size()), 0, SEGMENTS.size() - 1)]

func stop() -> void:
	if _stopped:
		return
	_stopped = true
	var m := multiplier()
	var bonus := reward * (m - 1)
	Profile.add_bonus(bonus)
	Audio.play("coin")
	_button.text = Loc.t("spun") % [m, bonus]
	_button.disabled = true

func _process(delta: float) -> void:
	if not _stopped:
		_phase += delta * 3.4
		queue_redraw()

func _draw() -> void:
	var w := size.x / SEGMENTS.size()
	var font := UIKit.font()
	for i in SEGMENTS.size():
		var m: int = SEGMENTS[i]
		draw_rect(Rect2(i * w + 2, 24, w - 4, 56), COLORS[m])
		draw_string(font, Vector2(i * w, 64), "x%d" % m, HORIZONTAL_ALIGNMENT_CENTER, w, 34)
	var x := pointer() * size.x
	draw_colored_polygon(PackedVector2Array([Vector2(x - 18, 0), Vector2(x + 18, 0), Vector2(x, 32)]), Color.WHITE)
