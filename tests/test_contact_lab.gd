extends SceneTree
func _initialize(): call_deferred("test")
func test():
	var lab=load("res://demo/contact_lab.tscn").instantiate()
	root.add_child(lab)
	lab.playing=false
	var first=-1
	var press=-1
	var last=-1
	var phase=-1
	for i in lab.samples.size():
		var sample=lab.samples[i]
		if sample.risk>0. and first<0: first=i
		if sample.pressure>.001:
			if press<0: press=i
			last=i
		if sample.gap<0.: quit(2); return
		if sample.skin>.97:phase=i
	if first<0 or first>=press or phase<0 or last>lab.samples.size()-2:
		quit(3);return
	if lab.samples[first].skin>.000001 or lab.samples[last+1].skin<=0. or absf(lab.samples.back().skin)>.001:
		quit(4);return
	lab.cursor=phase
	lab.queue_redraw()
	if "--lab-shot" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(OS.get_environment("LAB_SHOT"))!=OK:
			quit(5);return
	print("CONTACT_LAB samples ",lab.samples.size()," forecast ",first," contact ",press," release ",last+1)
	quit(0)