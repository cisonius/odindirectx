package graphics

import "core:fmt"
import "core:time"

shader_tuning_last_update: time.Tick
shader_tuning_clock_initialized: bool

DEFAULT_SHADER_TUNING :: ShaderTuning{
	toon_threshold = 0.48,
	toon_softness = 0.20,
	shadow_strength = 1.0,
	skin_fill = 0.72,
	hair_sheen = 0.22,
}

updateShaderTuning::proc(renderer: ^Renderer){
	now := time.tick_now()
	if !shader_tuning_clock_initialized {
		shader_tuning_last_update = now
		shader_tuning_clock_initialized = true
		return
	}
	delta_seconds := min(max(
		f32(time.duration_nanoseconds(time.tick_diff(shader_tuning_last_update, now))) / 1_000_000_000.0,
		0.0,
	), 0.1)
	shader_tuning_last_update = now

	tuning := &renderer.shader_tuning
	if isKeyDown(u32('Y')) { tuning.toon_threshold += 0.20 * delta_seconds }
	if isKeyDown(u32('H')) { tuning.toon_threshold -= 0.20 * delta_seconds }
	if isKeyDown(u32('U')) { tuning.toon_softness += 0.20 * delta_seconds }
	if isKeyDown(u32('J')) { tuning.toon_softness -= 0.20 * delta_seconds }
	if isKeyDown(u32('I')) { tuning.shadow_strength += 0.50 * delta_seconds }
	if isKeyDown(u32('K')) { tuning.shadow_strength -= 0.50 * delta_seconds }
	if isKeyDown(u32('O')) { tuning.skin_fill += 0.20 * delta_seconds }
	if isKeyDown(u32('L')) { tuning.skin_fill -= 0.20 * delta_seconds }
	if isKeyDown(u32('N')) { tuning.hair_sheen += 0.25 * delta_seconds }
	if isKeyDown(u32('M')) { tuning.hair_sheen -= 0.25 * delta_seconds }

}

queueShaderTuningOverlay::proc(renderer: ^Renderer){
	t := renderer.shader_tuning
	labels := [5]string{
		fmt.aprintf("Hold Y/H Toon cutoff: %.2f", t.toon_threshold),
		fmt.aprintf("Hold U/J Shadow softness: %.2f", t.toon_softness),
		fmt.aprintf("Hold I/K Shadow strength: %.2f", t.shadow_strength),
		fmt.aprintf("Hold O/L Skin fill: %.2f", t.skin_fill),
		fmt.aprintf("Hold N/M Hair sheen: %.2f", t.hair_sheen),
	}
	for i in 0..<len(labels){
		defer delete(labels[i])
		queueSimpleText(renderer, labels[i], 18, 1280, 20 + f32(i) * 26)
	}
}
