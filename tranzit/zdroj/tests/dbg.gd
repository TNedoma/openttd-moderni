extends SceneTree
func _init():
	var g := Game.new(); g.headless = true
	root.add_child(g)
	g.setup(1, 1990, 8, {"map": "cz"})
	var t: Dictionary = g.towns[0]
	var c: Vector2i = t.center
	var s := ""
	for dz in range(-16, 17):
		for dx in range(-22, 23):
			var p := c + Vector2i(dx, dz)
			var ch := "."
			if g.world.is_water(p.x, p.y): ch = "~"
			elif g.world.road[g.world.idx(p.x, p.y)] != 0: ch = "#"
			elif g.world.building[g.world.idx(p.x, p.y)] >= 0: ch = g.world.buildings[g.world.building[g.world.idx(p.x, p.y)]].kind[0]
			elif g.world.tile_max(p.x, p.y) - g.world.tile_min(p.x, p.y) >= 3.0: ch = "^"
			s += ch
		s += "\n"
	print(s); print(t.pop, " ", t.buildings.size())
	quit()
