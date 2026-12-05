extends SceneTree
func _init():
	var g := Game.new(); g.headless = true
	root.add_child(g)
	g.setup(7, 1990, 8, {})
	var bot = load("res://tests/bot.gd").new()
	var ra: Array = bot._station_site(g, g.towns[0].center, 4)
	print(ra)
	var a: Vector2i = ra[3]
	for k in 8:
		var n: Vector2i = a + World.DIRS8[k]
		var d0: Vector2i = World.DIRS8[1]; var d1: Vector2i = World.DIRS8[k]
		print(k, " dot=", Vector2(d0.x, d0.y).normalized().dot(Vector2(d1.x, d1.y).normalized()), " can=", g.world.can_have_rail(n.x, n.y), " rail=", g.world.rail[g.world.idx(n.x, n.y)], " road=", g.world.road[g.world.idx(n.x, n.y)], " dh=", absf(g.world.tile_h(n.x, n.y) - g.world.tile_h(a.x, a.y)))
	var r: Array = bot._rail_route(g, a, 1, a + Vector2i(6, 0), 1)
	print("route ", r)
	quit()
