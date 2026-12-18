// Linear colour. Supply normalized view-space inputs and a local mask.
// Thin fibres soften near grazing angles, specular never paints over seams.
float aster_sheen(float nv, float nl, float occlusion) {
 float f=1.0-clamp(nv,0.0,1.0);
 return f*f*(0.45+0.55*f)*smoothstep(-0.30,0.68,nl)*(1.0-clamp(occlusion,0.0,1.0));
}
vec3 aster_diffuse_wrap(vec3 base,vec3 warm,vec3 cool,float light,float soft_shadow,float mix_weight){
 float t=smoothstep(-0.35,0.78,light);
 float penumbra=4.0*t*(1.0-t);
 vec3 aster_warm_tone=mix(cool,warm,t);
 aster_warm_tone*=mix(vec3(1.0),vec3(1.042,0.962,0.974),penumbra*clamp(soft_shadow,0.0,1.0));
 return base*mix(vec3(1.0),aster_warm_tone,clamp(mix_weight,0.0,1.0));
}
float aster_fibre(float alignment,float spread,float mask){
 float d=alignment/max(0.035,spread);
 float v=1.0/(1.0+d*d);
 return v*v*clamp(mask,0.0,1.0);
}
