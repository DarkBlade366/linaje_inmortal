class_name ToneMaker
extends RefCounted
## Makes short sounds out of numbers: soft bell-like notes, one after another.
## They stand in for the real sound files until those exist.

const RATE := 22050
## How much of the second partial is mixed in: it is what makes it a bell.
const PARTIAL := 0.35
const ATTACK_SECONDS := 0.006

## Plays [param notes] in a row. Each note is [hertz, seconds, loudness]: a
## pitch of 0 is a silence, and the loudness goes from 0 to 1.
static func make(notes: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	for note: Array in notes:
		data.append_array(_note(float(note[0]), float(note[1]), float(note[2])))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream


## How long a sound made of those notes lasts.
static func seconds_of(notes: Array) -> float:
	var total := 0.0
	for note: Array in notes:
		total += maxf(float(note[1]), 0.0)
	return total


static func _note(hertz: float, seconds: float, loudness: float) -> PackedByteArray:
	var count := maxi(int(round(maxf(seconds, 0.0) * RATE)), 0)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var volume := clampf(loudness, 0.0, 1.0)
	for index in range(count):
		var time := float(index) / RATE
		var sample := 0.0
		if hertz > 0.0:
			var wave := sin(TAU * hertz * time) + PARTIAL * sin(TAU * hertz * 2.0 * time)
			# A quick rise and a fade that reaches silence at the end of the note.
			var rise := minf(time / ATTACK_SECONDS, 1.0)
			var fade := pow(1.0 - float(index) / count, 2.0)
			sample = wave / (1.0 + PARTIAL) * rise * fade * volume
		bytes.encode_s16(index * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return bytes
