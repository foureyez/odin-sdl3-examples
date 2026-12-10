package examples

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

vec3 :: [3]f32
vec2 :: [2]f32

ObjData :: struct {
	positions: []vec3,
	normals:   []vec3,
	uvs:       []vec2,
	faces:     []ObjFaceIndex,
}

// Zero-based indices into the `ObjData` arrays for one corner of a triangle.
ObjFaceIndex :: struct {
	pos:    uint,
	normal: uint,
	uv:     uint,
}

// Parses a triangulated OBJ file from assets/models. Faces must specify position, uv and normal indices (`f v/vt/vn ...`).
// Free the result with `obj_destroy`.
obj_load :: proc(filename: string) -> ObjData {
	path := fmt.tprintf("assets/models/%s", filename)
	data, err := os.read_entire_file(path, context.temp_allocator)
	fmt.assertf(err == nil, "unable to read model: %s, error: %v", path, err)

	positions := make([dynamic]vec3)
	normals := make([dynamic]vec3)
	uvs := make([dynamic]vec2)
	faces := make([dynamic]ObjFaceIndex)

	input := string(data)
	for line in strings.split_lines_iterator(&input) {
		rest := line
		keyword := strings.fields_iterator(&rest) or_continue

		switch keyword {
		case "v":
			append(&positions, vec3{parse_f32(&rest), parse_f32(&rest), parse_f32(&rest)})
		case "vn":
			append(&normals, vec3{parse_f32(&rest), parse_f32(&rest), parse_f32(&rest)})
		case "vt":
			append(&uvs, vec2{parse_f32(&rest), parse_f32(&rest)})
		case "f":
			append(&faces, parse_face_index(&rest), parse_face_index(&rest), parse_face_index(&rest))
		}
	}

	return {positions = positions[:], normals = normals[:], uvs = uvs[:], faces = faces[:]}
}

obj_destroy :: proc(obj: ObjData) {
	delete(obj.positions)
	delete(obj.normals)
	delete(obj.uvs)
	delete(obj.faces)
}

// Flattens the faces into one vertex per face corner with a matching sequential index buffer. Caller owns both slices.
obj_to_mesh :: proc(obj: ObjData) -> (vertices: []PositionTextureVertex, indices: []u16) {
	assert(len(obj.faces) <= int(max(u16)) + 1, "model has too many vertices for a 16-bit index buffer")

	vertices = make([]PositionTextureVertex, len(obj.faces))
	indices = make([]u16, len(obj.faces))
	for face, i in obj.faces {
		uv := obj.uvs[face.uv]
		vertices[i] = {
			position = obj.positions[face.pos],
			uv       = {uv.x, 1 - uv.y}, // OBJ uv origin is bottom-left, textures are top-left
		}
		indices[i] = u16(i)
	}
	return
}

// Parses the next whitespace separated field in `s` as an f32.
parse_f32 :: proc(s: ^string) -> f32 {
	field, ok := strings.fields_iterator(s)
	assert(ok, "unexpected end of line")
	value: f32
	value, ok = strconv.parse_f32(field)
	fmt.assertf(ok, "invalid float: %q", field)
	return value
}

// Parses the next whitespace separated `v/vt/vn` field in `s`, converting the 1-based indices to 0-based.
parse_face_index :: proc(s: ^string) -> ObjFaceIndex {
	field, ok := strings.fields_iterator(s)
	assert(ok, "unexpected end of line")

	next_index :: proc(s: ^string) -> uint {
		part, ok := strings.split_by_byte_iterator(s, '/')
		fmt.assertf(ok, "face must be in the form v/vt/vn")
		value: uint
		value, ok = strconv.parse_uint(part)
		fmt.assertf(ok && value > 0, "invalid face index: %q", part)
		return value - 1
	}

	return {pos = next_index(&field), uv = next_index(&field), normal = next_index(&field)}
}
