class_name VaultBuilder
extends RefCounted
## Builds the village chapel's shallow barrel vault at the design doc's real size:
## 5 m wide, 6 m long, springing from 4 m walls and rising 1.25 m to a 5.25 m crown.
## UV x runs across the vault (wall to wall), UV y runs along it (far end to near end).

const WIDTH := 5.0
const LENGTH := 6.0
const WALL_HEIGHT := 4.0
const RISE := 1.25


static func radius() -> float:
	return (WIDTH * WIDTH / 4.0 + RISE * RISE) / (2.0 * RISE)


static func half_angle() -> float:
	return asin(WIDTH / 2.0 / radius())


static func center_y() -> float:
	return WALL_HEIGHT + RISE - radius()


## Arc length from wall to wall, in meters (about 5.8 m for the chapel).
static func arc_length() -> float:
	return 2.0 * radius() * half_angle()


static func build_mesh(arc_steps: int = 48, length_steps: int = 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := radius()
	var theta := half_angle()
	var cy := center_y()
	for j in length_steps:
		for i in arc_steps:
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1),
				Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			for c: Vector2i in corners:
				var u := float(c.x) / arc_steps
				var v := float(c.y) / length_steps
				var a := lerpf(-theta, theta, u)
				var point := Vector3(r * sin(a), cy + r * cos(a), lerpf(-LENGTH / 2.0, LENGTH / 2.0, v))
				st.set_normal(-Vector3(sin(a), cos(a), 0.0))
				st.set_uv(Vector2(u, v))
				st.add_vertex(point)
	st.generate_tangents()
	return st.commit()


## The texture coordinate of a point on the vault, in the vault's local space.
static func uv_at(local_point: Vector3) -> Vector2:
	var theta := half_angle()
	var a := atan2(local_point.x, local_point.y - center_y())
	var u := clampf((a + theta) / (2.0 * theta), 0.0, 1.0)
	var v := clampf((local_point.z + LENGTH / 2.0) / LENGTH, 0.0, 1.0)
	return Vector2(u, v)
