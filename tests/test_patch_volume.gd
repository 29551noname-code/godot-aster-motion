extends SceneTree
## Independent checks of the polynomial, its derivatives and bounded updates.
const Volume = preload("res://addons/aster_motion/patch_volume.gd")
var checks := 0
var failures := 0

func check(ok:bool, message:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func zeros(n:int) -> Array:
	var rows := []
	for i in n: rows.append([0.,0.,0.])
	return rows

func tetrahedron() -> void:
	# Signed volume of a tetrahedron with one vertex at the origin.
	var s := Volume.new()
	var rows := zeros(4)
	rows[0] = [0.,.125,0.]
	check(s.configure(6,rows,[1,2,3,0,4,5,0,1,4],[1./6.,-.4,.25]),"configure tetrahedron")
	var a := Vector3(1.1,.2,-.12)
	var b := Vector3(.23,.82,.04)
	var c := Vector3(-.15,.09,1.21)
	var t := Vector3(.03,.04,.02)
	s.basis[0]=t
	s.basis[1]=a
	s.basis[2]=b
	s.basis[3]=c
	s.basis[4]=Vector3.RIGHT
	s.basis[5]=Vector3.UP
	var expected := Basis(a,b,c).determinant()/6. + .125*t.y - .4*t.z + .25*Basis(t,a,Vector3.RIGHT).determinant()
	check(absf(s.evaluate()-expected)<2.e-7,"determinant and carrier columns")
	var derivative := s.gradient.duplicate()
	var h := .002
	for k in s.limit:
		var saved := s.basis[k]
		for axis in 3:
			var dv := Vector3.ZERO
			dv[axis]=h
			s.basis[k]=saved+dv
			var high := s.evaluate(false)
			s.basis[k]=saved-dv
			var low := s.evaluate(false)
			s.basis[k]=saved
			check(absf((high-low)/(2.*h)-derivative[k][axis])<.00002,
					"central difference at column %d component %d" % [k,axis])
	check(s.gradient==derivative,"value-only read preserves gradient")
	s.basis[3] = -c
	check(absf(s.evaluate(false)-expected+Basis(a,b,c).determinant()/3.)<3.e-7,
			"reversing a tetrahedron reverses its signed contribution")

func translations() -> void:
	var s := Volume.new()
	var rows := zeros(4)
	rows[0]=[0.,1.,0.]
	check(s.configure(4,rows,[],[]),"unit area piston")
	s.basis[0]=Vector3(.003,.012,-.005)
	check(not s.project() and s.error=="locked","no motion without mobility")
	check(s.mobility(0,Vector3.UP*.006,Vector3.ZERO),"one free translation")
	var initial := s.basis[0]
	check(s.project(0.) and s.steps==0 and s.basis[0]==initial,"zero strength leaves pose unchanged")
	check(s.project(.5) and absf(s.initial-.012)<1.e-7 and absf(s.evaluate(false)-.006)<1.e-7,
			"half strength removes half the signed volume")
	check(s.project(1.,4,.002) and absf(s.evaluate(false)-.004)<1.e-7,
			"translation cap applies across all passes")
	check(s.basis[0].x==initial.x and s.basis[0].z==initial.z,"locked components stay put")
	check(s.project() and absf(s.evaluate(false))<1.e-7,"full projection")
	s.reset()
	check(s.steps==0 and s.initial==0. and s.estimated==0. and s.basis[0]==Vector3.ZERO,"reset")
	s.basis[0]=initial
	check(s.project() and absf(s.evaluate(false))<1.e-7,"reset keeps configured mobility")

func nonlinear() -> void:
	# A box of depth 1 has excess volume (1+x)(1+y)-1.
	var rows := zeros(8)
	rows[0]=[1.,0.,0.]
	rows[4]=[0.,1.,0.]
	var s := Volume.new()
	check(s.configure(9,rows,[0,4,8],[1.]),"two independent carriers")
	check(s.mobility(0,.01*Vector3.RIGHT,Vector3.ZERO) and s.mobility(1,.01*Vector3.UP,Vector3.ZERO),"box mobility")
	var errors := []
	for passes in [1,4]:
		s.basis[0]=.017*Vector3.RIGHT
		s.basis[4]=.012*Vector3.UP
		s.basis[8]=Vector3.BACK
		check(absf(s.evaluate(false)-(1.017*1.012-1.))<1.e-7,"box geometry")
		check(s.project(1.,passes),"nonlinear solve")
		# Read the full polynomial after projection. The estimate is linearized.
		errors.append(absf(s.evaluate(false)))
		check(s.basis[8]==Vector3.BACK,"read-only carrier untouched")
	check(errors[0]>.00001 and errors[1]<1.e-6,"iterations reduce the actual residual")

func scale_axis() -> void:
	var s := Volume.new()
	var rows := zeros(4)
	var axis := Basis(Vector3.BACK,.48).x
	rows[0]=[0.,1.,0.]
	rows[1]=[axis.x,axis.y,axis.z]
	check(s.configure(4,rows,[],[]),"rotated axis")
	s.basis[0]=Vector3.UP*(axis.x-1.)
	s.basis[1]=1.06*axis-Vector3.RIGHT
	check(s.mobility(0,Vector3.ZERO,Vector3.RIGHT*.06),"local scale freedom")
	check(s.project(1.,4,.01,.02) and absf(s.axial[0].x+.02)<1.e-7,"scale cap over four passes")
	check((s.basis[1]+Vector3.RIGHT).normalized().is_equal_approx(axis),"no artificial shear")
	check(s.project() and absf((s.basis[1]+Vector3.RIGHT).length()-1.)<1.e-6,"restore length")

func rollback() -> void:
	# V(x,y) = x*y + c. At x=y=.01 and c=.0001 the first update
	# reaches x=y=0. The remaining error has no movable gradient.
	var s:=Volume.new()
	var rows:=zeros(8)
	rows[0]=[0.,0.,1.]
	check(s.configure(9,rows,[0,4,8],[1.]),"stationary point profile")
	check(s.mobility(0,Vector3.RIGHT*.01,Vector3.ZERO) and s.mobility(1,Vector3.UP*.01,Vector3.ZERO),
			"unlock only x and y")
	s.basis[0]=Vector3(.01,.0,.0001)
	s.basis[4]=Vector3.UP*.01
	s.basis[8]=Vector3.BACK
	var inputs:=s.basis.duplicate()
	check(s.project(1.,1) and absf(s.evaluate(false)-.0001)<1.e-7,"first update reaches the stationary point")
	s.basis=inputs.duplicate()
	check(not s.project(1.,2) and s.error=="locked","second pass detects a locked residual")
	check(s.basis==inputs and s.steps==0 and s.axial[0]==Vector3.ZERO,"rollback restores the entire free pose")
	s.basis[8]=Vector3.INF
	check(not s.project(),"reject non-finite carrier columns")
	var large:=Volume.new()
	var linear:=zeros(4)
	linear[0]=[1.e20,0.,0.]
	check(large.configure(4,linear,[],[]) and large.mobility(0,Vector3.RIGHT,Vector3.ZERO),"large finite gradient")
	large.basis[0]=Vector3(.02,.0,.0)
	var before:=large.basis.duplicate()
	var success:=large.project()
	check((success and large.basis[0].is_finite()) or (not success and large.error!="" and large.basis==before),
			"denominator overflow fails without a partial result")

func invalid() -> void:
	var s := Volume.new()
	check(is_nan(s.evaluate()) and not s.project(),"unconfigured projector")
	var rows := zeros(4)
	for item in [[0,[],[],[]],[3,rows,[],[]],[2049,rows,[],[]],[4,zeros(3),[],[]],
			[4,rows,[0,2],[1.]],[4,rows,[0,1,4],[1.]],[4,rows,[0,1.4,3],[1.]],
			[4,rows,[0,0,3],[1.]],[4,rows,[2,0,1],[1.]],[7,rows,[4,5,6],[1.]],
			[4,rows,[0,1,3],[INF]],[4,rows,[0,1,3],[NAN]],[4,rows,[0,1,3],[1.e50]]]:
		check(not s.configure(item[0],item[1],item[2],item[3]) and not s.ready,"reject malformed polynomial")
	for bad in [[1.,2.],[1.,NAN,0.],[0.,INF,0.],[0.,1.e50,0.],null]:
		var invalid_rows := rows.duplicate(true)
		invalid_rows[2]=bad
		check(not s.configure(4,invalid_rows,[],[]),"reject invalid linear coefficient")
	check(s.configure(4,rows,[],[]) and s.ready,"recover after rejected input")
	for bad in [-1,1]:
		check(not s.mobility(bad,Vector3.ONE,Vector3.ONE),"reject invalid control")
	for bad in [Vector3.LEFT,Vector3.INF,Vector3(0.,NAN,0.)]:
		check(not s.mobility(0,bad,Vector3.ZERO) and not s.mobility(0,Vector3.ZERO,bad),"reject invalid mobility")
	for item in [[NAN,1,.01,.02],[1.,0,.01,.0],[1.,5,.01,.0],[1.,1,.0,.02],[1.,1,.01,-.02],[1.,1,INF,.02]]:
		check(not s.project(item[0],item[1],item[2],item[3]),"reject invalid projection bounds")
	s.basis[0]=Vector3(NAN,0.,0.)
	check(not s.project(),"non-finite control")
	# A finite amplitude can still overflow a single-precision squared
	# mobility. Either reject it at setup or fail before corrupting a pose.
	var extreme:=Volume.new()
	rows[0]=[1.,0.,0.]
	check(extreme.configure(4,rows,[],[]),"finite polynomial for range check")
	extreme.basis[0]=Vector3(.01,.0,.0)
	var accepted:=extreme.mobility(0,Vector3(1.e25,0.,0.),Vector3.ZERO)
	if accepted:accepted=extreme.project()
	check(not accepted and extreme.error!="" and extreme.basis[0].is_finite(),"overflow cannot poison a valid pose")

func _initialize() -> void:
	tetrahedron()
	translations()
	nonlinear()
	scale_axis()
	rollback()
	invalid()
	print("PATCH_VOLUME_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
