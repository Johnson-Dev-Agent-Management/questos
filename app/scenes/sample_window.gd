extends RefCounted
## One opt-in calibration window. Times are monotonic microseconds, at _process entry.
const SETTLE_US := 3_000_000
const SAMPLE_US := 15_000_000
const MAX_GAPS := 16_384
const BUFFER_PERIOD_US := 500_000

var start_us: int
var first_us := -1
var previous_us := -1
var over_20ms := 0
var gaps := PackedInt64Array()
var next_buffer_us: int
var buffer_min := -1
var buffer_max := -1
var buffer_samples: Array[Array] = []
var buffer_unavailable := false
var overflow := false


func _init(now_us: int) -> void:
	start_us = now_us + SETTLE_US
	next_buffer_us = start_us


func add_callback(now_us: int) -> bool:
	if now_us < start_us:
		return false
	if previous_us < 0:
		first_us = now_us
	else:
		if gaps.size() == MAX_GAPS:
			overflow = true
			return true
		var gap := now_us - previous_us
		gaps.append(gap)
		if gap > 20_000:
			over_20ms += 1
	previous_us = now_us
	return now_us - first_us >= SAMPLE_US


func observe_buffers(now_us: int, bytes: int) -> void:
	buffer_samples.append([now_us - start_us, bytes if bytes > 0 else null])
	next_buffer_us = now_us + BUFFER_PERIOD_US
	if bytes <= 0:
		buffer_unavailable = true
		return
	buffer_min = bytes if buffer_min < 0 else mini(buffer_min, bytes)
	buffer_max = maxi(buffer_max, bytes)


func metrics() -> Dictionary:
	var sorted := gaps.duplicate()
	sorted.sort()
	var peak = null if buffer_unavailable or buffer_samples.is_empty() else buffer_max
	return {
		"buffer_peak_bytes": peak,
		"p95_us": sorted[ceili(0.95 * sorted.size()) - 1],
		"p99_us": sorted[ceili(0.99 * sorted.size()) - 1],
		"max_us": sorted[-1],
		"over_20ms": over_20ms
	}


func record(level: String) -> Dictionary:
	return {"level": level, "metrics": metrics(), "duration_us": previous_us - first_us,
		"first_callback_offset_us": first_us - start_us, "callback_gaps_us": Array(gaps),
		"buffer_samples_offset_us_bytes": buffer_samples}
