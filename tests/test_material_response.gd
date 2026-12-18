extends SceneTree
func _initialize():call_deferred("check")
func check():
	var view=SubViewport.new()
	view.size=Vector2i(160,96)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var mat=ShaderMaterial.new()
	var sh=Shader.new()
	sh.code="""shader_type canvas_item;
#include "res://addons/aster_motion/material_response.gdshaderinc"
void fragment(){
 vec3 base=vec3(.30);
 vec3 tone=aster_diffuse_wrap(base,vec3(1.10,.87,.9),vec3(.67,.84,1.32),UV.x*2.0-1.0,1.,1.);
 float edge=aster_sheen(UV.y,1.,.0);
 float fibre=aster_fibre(UV.y-.5,.064,1.);
 COLOR=vec4(tone+vec3(edge*.11+fibre*.21),1.);
}"""
	mat.shader=sh
	var chip=ColorRect.new()
	chip.size=Vector2(160,96)
	chip.material=mat
	view.add_child(chip)
	for i in 4:await RenderingServer.frame_post_draw
	var image=view.get_texture().get_image()
	var warm=image.get_pixel(144,83)
	var dark=image.get_pixel(18,83)
	var mid=image.get_pixel(18,48)
	var edge=image.get_pixel(18,3)
	var ok=warm.r>warm.b and dark.b>dark.r and edge.b>dark.b and mid.b>edge.b
	print("MATERIAL_RESPONSE ",ok," ",[warm,dark,mid,edge])
	view.queue_free()
	quit(int(not ok))
