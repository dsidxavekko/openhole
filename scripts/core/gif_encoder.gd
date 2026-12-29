class_name GifEncoder
extends RefCounted
## Animated GIF (GIF89a) writer in pure GDScript: a fixed 3-3-2 palette, no
## dithering, LZW compression. It touches no scene and no autoload, so the
## encoding can run on a worker thread.

const CLEAR := 256
const END := 257
const FIRST := 258
const MAX_CODES := 4096


## `frames` are RGBA8 byte arrays of width * height pixels each; `delay_cs` is
## the delay between frames in hundredths of a second.
static func encode(width: int, height: int, delay_cs: int, frames: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array("GIF89a".to_ascii_buffer())
	_u16(out, width)
	_u16(out, height)
	out.append(0xF7) # global palette, 8 bits per channel, 256 entries
	out.append(0) # background colour index
	out.append(0) # pixel aspect ratio
	for i in 256:
		out.append(((i >> 5) & 7) * 36)
		out.append(((i >> 2) & 7) * 36)
		out.append((i & 3) * 85)
	# NETSCAPE2.0 application block: loop forever.
	out.append_array(PackedByteArray([0x21, 0xFF, 0x0B]))
	out.append_array("NETSCAPE2.0".to_ascii_buffer())
	out.append_array(PackedByteArray([0x03, 0x01, 0x00, 0x00, 0x00]))
	for frame in frames:
		# Graphic control: keep the frame, delay, no transparency.
		out.append_array(PackedByteArray([0x21, 0xF9, 0x04, 0x00]))
		_u16(out, delay_cs)
		out.append_array(PackedByteArray([0x00, 0x00]))
		# Image descriptor: the whole canvas, no local palette.
		out.append(0x2C)
		_u16(out, 0)
		_u16(out, 0)
		_u16(out, width)
		_u16(out, height)
		out.append(0x00)
		out.append(8) # LZW minimum code size
		_sub_blocks(out, lzw(indices(frame, width * height)))
	out.append(0x3B)
	return out


## One palette index per pixel: 3 bits of red, 3 of green, 2 of blue.
static func indices(rgba: PackedByteArray, count: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(count)
	for i in count:
		var p := i * 4
		out[i] = (rgba[p] & 0xE0) | ((rgba[p + 1] & 0xE0) >> 3) | (rgba[p + 2] >> 6)
	return out


## LZW-compressed codes of `pixels`, packed least significant bit first.
static func lzw(pixels: PackedByteArray) -> PackedByteArray:
	var w := BitWriter.new()
	var size := 9
	var table := {}
	var next := FIRST
	w.put(CLEAR, size)
	if pixels.is_empty():
		w.put(END, size)
		return w.finish()
	var prefix := int(pixels[0])
	for i in range(1, pixels.size()):
		var c := int(pixels[i])
		var key := (prefix << 8) | c
		if table.has(key):
			prefix = table[key]
			continue
		w.put(prefix, size)
		# Widen the codes before the new entry is counted, as the decoder does.
		if next > (1 << size) - 1 and size < 12:
			size += 1
		table[key] = next
		next += 1
		if next >= MAX_CODES - 1:
			# The table is full: start over, as the decoder expects.
			w.put(CLEAR, size)
			table.clear()
			next = FIRST
			size = 9
		prefix = c
	w.put(prefix, size)
	w.put(END, size)
	return w.finish()


static func _sub_blocks(out: PackedByteArray, data: PackedByteArray) -> void:
	var i := 0
	while i < data.size():
		var n := mini(255, data.size() - i)
		out.append(n)
		out.append_array(data.slice(i, i + n))
		i += n
	out.append(0)


static func _u16(out: PackedByteArray, v: int) -> void:
	out.append(v & 0xFF)
	out.append((v >> 8) & 0xFF)


class BitWriter extends RefCounted:
	var out := PackedByteArray()
	var _acc := 0
	var _bits := 0

	func put(code: int, size: int) -> void:
		_acc |= code << _bits
		_bits += size
		while _bits >= 8:
			out.append(_acc & 0xFF)
			_acc >>= 8
			_bits -= 8

	func finish() -> PackedByteArray:
		if _bits > 0:
			out.append(_acc & 0xFF)
		_acc = 0
		_bits = 0
		return out
