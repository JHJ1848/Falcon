shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Uniforms shared by all copies of this cartridge.
uniform vec4 mount;    // hinge radius, hinge z, reach, gimbal z
uniform vec4 section;  // exit aspect, grade, airframe
uniform vec4 link;     // sleeve trunnion (r,z) and leaf eye (r,z)
uniform float leaf_tan;
uniform vec3 barrel;   // tube length, fraction of stroke per joint, leaf frequency
instance uniform vec4 stroke = vec4(0.);       // cam, sleeve motion, rotor, oscillation
instance uniform vec4 combustion = vec4(0.);   // fuel, retained heat, reheat, projected detail
instance uniform vec4 gimbal = vec4(1.,0.,1.,0.); // cos/sin of pitch then yaw

// Installation steps on the single-engine test stand. The vertices of
// omitted rigid parts collapse together without a discard on flying jets.
instance uniform float assembly_step = 0.;

// Same linear alloy table and identifiers as the display engine lathe.
const vec4 FINISH[15] = vec4[15](
	vec4(.233,.245,.265,.36),vec4(.552,.583,.584,.25),vec4(.301,.268,.224,.405),
	vec4(.098,.112,.137,.414),vec4(.074,.084,.095,.498),vec4(.015,.018,.023,.701),
	vec4(.410,.389,.342,.568),vec4(.353,.374,.393,.343),vec4(.391,.235,.101,.340),
	vec4(.058,.042,.029,.479),vec4(.156,.181,.211,.305),vec4(.176,.192,.209,.435),
	vec4(.145,.153,.153,.526),vec4(.273,.061,.016,.438),vec4(.109,.122,.134,.398));
const float METAL[15] = float[15](.88,.95,.89,.81,.31,.14,.08,.84,.89,.62,.79,.44,.16,.32,.81);

varying vec4 sheet; // radius, tangent position, axial fraction, stable sector identity
varying flat int role;

vec2 swing(vec2 p, vec2 cs) {
	return vec2(cs.x*p.x+cs.y*p.y, cs.x*p.y-cs.y*p.x);
}

vec3 vector_thrust(vec3 p) {
	p.yz = swing(p.yz,vec2(gimbal.x,-gimbal.y));
	p.xz = swing(p.xz,gimbal.zw);
	return p;
}

void vertex() {
	float id = length(UV2);
	role = int(id+.5);
	vec2 radial = UV2/id;
	vec2 tangent = vec2(-radial.y, radial.x);
	sheet = vec4(length(VERTEX.xy), dot(VERTEX.xy,tangent), (VERTEX.z-mount.y)/mount.z,
			dot(radial,vec2(4.035,5.971)));
	if (role==2) {
		VERTEX.z += stroke.y;
	} else if (role==6) {
		vec2 shaft = vec2(cos(stroke.z),-sin(stroke.z));
		VERTEX.xy = swing(VERTEX.xy,shaft);
		NORMAL.xy = swing(NORMAL.xy,shaft);
	} else if (role==4 || role==5 || role==7 || role==8) {
		// Side petals on the VX move farther than its upper and lower shields.
		float angle = stroke.x * (section.w>1.5 ? 1.-.10*abs(radial.y) : 1.);
		if (section.z>4.5) {
			// Small opposing cooling corrections on the split-film leaf banks.
			// Each floating seal rides below its two neighbours.
			float trim = .009*combustion.z;
			angle += role==5 ? -trim : trim*sin(sheet.w+stroke.w);
		}
		vec2 cs = vec2(cos(angle),sin(angle));
		if (role==7) {
			// Each telescoping jack follows both independently moving pins.
			vec2 heel = link.xy + vec2(0.,stroke.y);
			vec2 eye = mount.xy + swing(link.zw-mount.xy,cs);
			vec3 a = vec3(heel.x*radial*section.xy,heel.y);
			vec3 b = vec3(eye.x*radial*section.xy,eye.y);
			if (section.w>1.5) {
				vec3 pivot = vec3(0.,0.,mount.w);
				b = pivot + vector_thrust(b-pivot);
			}
			float separation = length(b-a);
			vec3 axis = (b-a)/separation;
			vec3 across = normalize(cross(vec3(tangent,0.),axis));
			vec3 along = cross(axis,across);
			float extension = floor(VERTEX.z)*barrel.y*(separation-barrel.x);
			VERTEX = a + axis*(extension+fract(VERTEX.z))
					+ across*dot(radial,VERTEX.xy) + sheet.y*along;
			NORMAL = axis*NORMAL.z + across*dot(radial,NORMAL.xy) + along*dot(tangent,NORMAL.xy);
		} else {
			vec2 arm = vec2(dot(radial,VERTEX.xy),VERTEX.z);
			vec2 moved = mount.xy + swing(arm-mount.xy,cs);
			VERTEX = vec3(VERTEX.xy+(moved.x-arm.x)*radial,moved.y);
			vec2 facing = swing(vec2(dot(radial,NORMAL.xy),NORMAL.z),cs);
			NORMAL = vec3(facing.x*radial+dot(tangent,NORMAL.xy)*tangent,facing.y);
		}
	}
	if (role!=1 && role!=6 && role!=7 && section.w>1.5) {
		// Form the oval shroud before applying the rigid gimbal rotation.
		// The rotor itself stays circular inside the oval transition.
		vec2 aspect = section.xy;
		VERTEX.xy *= aspect;
		NORMAL = normalize(vec3(NORMAL.xy/aspect,NORMAL.z));
		if (role!=2) {
			vec3 pivot = vec3(0.,0.,mount.w);
			VERTEX = pivot + vector_thrust(VERTEX-pivot);
			NORMAL = vector_thrust(NORMAL);
		}
	}
	if (assembly_step > .5) {
		bool wings = role==4 || role==5 || role==7;
		if ((assembly_step < 1.5) == wings) VERTEX=vec3(0.,0.,mount.w);
	}
}

void fragment() {
	int kind = clamp(int(UV.x+.5),0,14);
	float load = UV.y;
	float u = clamp(sheet.z,0.,1.);
	float fuel = combustion.x;
	float heat = combustion.y;
	float wet = combustion.z;
	float fine = combustion.w;
	float radius = sheet.x;
	bool shingle = role==4 || role==5;
	bool liner = shingle && load>.68;
	vec4 alloy = FINISH[kind];
	// The outdoor flight sky and sun are much brighter than the hangar.
	// Weathered titanium has a broader specular lobe than bright stock.
	float metallic = METAL[kind]*.886;
	vec3 paint = alloy.rgb*.618;
	float rough = alloy.a+.138;
	float slot = 0.;
	float edge = 0.;
	float fin = 1.;
	// Temper colours follow the actual moving pieces and turn to a darker
	// oxide near the lip. Interior refractory tiles are soot-stained.
	if (shingle) {
		float temper = smoothstep(.28,1.,u);
		vec3 bloom = vec3(.39,.461,.554) + vec3(.141,.094,.113)
				*cos(13.7*u+.43*sheet.w+vec3(0.,2.1,4.2));
		vec3 patina = mix(vec3(.66,.77,.94),vec3(1.,.77,.569),
				.5+.5*sin(6.9*u+.413*sheet.w));
		paint *= mix(vec3(1.),bloom,.91*temper)*mix(vec3(1.),patina,.54);
		rough += .079*temper;
		if (fine>.01) {
			// Stamped fasteners and channels, filtered out before subpixel
			// details can alias. No textures or screen reads on the flight path.
			float across = abs(sheet.y);
			float span = leaf_tan*radius*(.954-.14*u);
			float z = u*mount.z;
			float aa = max(.0006,.53*length(fwidth(vec2(sheet.y,z))));
			float grain = 129.*z+sheet.w+.91*sin(64.*sheet.y);
			float brush = sin(6.283185*grain)*(1.-smoothstep(.13,.49,fwidth(grain)));
			rough += .025*fine*brush;
			paint *= 1.+.036*brush*fine;
			if (liner) {
				float pitch = abs(fract(sheet.y*25.)-.5);
				slot = (1.-smoothstep(.029,.089+aa*18.,pitch))*(1.-smoothstep(.005,.017,aa))*fine;
			} else if (role==4) {
				float seat = length(vec2(across-.637*span,min(abs(u-.137),abs(u-.635))*mount.z));
				float stud = clamp((.011-seat)/aa+.5,0.,1.);
				float hole = clamp((.005-seat)/aa+.5,0.,1.);
				float rim = clamp((.007-abs(across-span+.009))/aa+.5,0.,1.);
				float filter_rim = fine*(1.-smoothstep(.008,.032,aa));
				paint *= 1.+(.24*rim+.64*stud-1.27*hole)*filter_rim;
				rough -= .09*(rim+stud-hole)*filter_rim;
				edge = rim*filter_rim;
			}
		}
	} else if (role==8 && fine>.01) {
		// Scarf joints and recessed purge slots follow the contracting throat.
		float segment = atan(UV2.y,UV2.x)*barrel.z + 2.38*radius;
		float folded = fract(segment);
		float aa = max(.008,fwidth(segment)*.68);
		float visible = fine*(1.-smoothstep(.09,.38,aa));
		float arc = abs(folded-.5);
		float split = 1.-smoothstep(.006,.023+aa,arc);
		float port = (1.-smoothstep(.128,.157+aa,arc))
				*(1.-smoothstep(.004,.008+fwidth(radius),abs(radius-.467)));
		fin -= visible*(.53*split+.49*port+.221*folded);
		rough += .082*(1.-fin);
		paint *= fin;
	}
	paint *= 1.-.762*smoothstep(.42,.83,load);
	if (liner) {
		paint *= .54-.28*u-.17*slot;
	}
	if (role==6 || (role==3 && load>.57)) {
		paint *= .45;
		rough += .11;
	}
	ALBEDO = paint;
	METALLIC = metallic;
	SPECULAR = .321;
	ROUGHNESS = clamp(rough,.391,.86);
	AO = 1.-.49*load;
	AO_LIGHT_AFFECT = .63;

	// Metal soak survives a flameout. Reflected plume light follows fuel
	// immediately, with a hot amber depth and a blue-violet lip at reheat.
	float cooled = (section.z-1.)*.029 + (section.w>1.5 ? .077 : 0.);
	float temp = heat*load*(1.-cooled*(1.-load));
	if (liner || role==8) {
		temp *= .85-.36*u-.073*slot;
	}
	float incandescent = smoothstep(.126,1.,temp);
	vec3 radiation = vec3(.596,.039+.093*temp,.008+.019*temp)*incandescent*incandescent;
	radiation *= fin;
	vec3 reflection = vec3(0.);
	float ignition = smoothstep(.035,.42,fuel);
	if (shingle) {
		float rim = smoothstep(.65,1.,u);
		float facing = 1.-clamp(dot(NORMAL,VIEW),0.,1.);
		vec3 bounce = mix(vec3(.97,.21,.038),vec3(.16,.349,1.),
				(.34+.65*wet)*smoothstep(.26,.93,u));
		float axial = .72+.28*sin(29.*u+.26*sheet.w);
		float capture = liner ? (.019+.064*(1.-u))*(1.-.48*slot)*axial :
				.012*rim+.026*edge+.044*rim*smoothstep(.44,.61,load);
		reflection = bounce*ignition*fuel*capture*(.61+.58*facing)*(1.-cooled);
		// A narrow straw-coloured reflection follows the hot edges at grazing
		// angles. It fades rapidly when the burner shuts off.
		reflection += ignition*wet*(.013+.064*edge)*vec3(1.,.32,.087)*rim*facing;
	} else if (role==8) {
		float gradient = 1.-smoothstep(.418,.72,radius);
		reflection = vec3(.126,.032,.009)*fuel*ignition*gradient*fin;
	}
	// Recessed flame holders, turbine gaps and hot hub are actual occluding
	// surfaces. At distance the integrated chamber retains its radial profile.
	vec3 light = vec3(0.);
	if (role==3 || role==6 || (role==1 && section.w>1.5 && load>.4)) {
		float glow = smoothstep(.58,.94,load);
		float roll = 1.+(.067-.007*section.z)*sin(8.17*stroke.w+45.*radius+sheet.w);
		float pilot = ignition*(.24+.76*fuel)*roll;
		radiation *= role==6 ? .247 : .489;
		if (kind==9) {
			float ring = 1.-smoothstep(.011,.064,abs(radius-.336));
			float core = 1.-smoothstep(.045,.341,radius);
			vec3 fire = mix(vec3(.76,.121,.023),vec3(1.487,.492,.109),wet);
			light = fire*pilot*(.26+.37*ring+.42*core+.07*glow);
			light *= mix(1.,.686,fine);
		} else {
			float gaps = kind==14 ? .107 : .063;
			vec3 backlight = mix(vec3(1.,.15,.026),vec3(1.,.293,.067),wet);
			if (kind==5 && load>.95) {
				gaps = .367;
			}
			light = backlight*pilot*(glow*gaps+.012);
		}
	}
	if (section.w>1.5 && (role==1 || role==6) && load>.4) {
		float metallic = float(kind==14 || kind==7 || kind==1 || kind==2);
		float axial = max(0.,dot(normalize(NORMAL),VIEW));
		// Cool reflected skylight marks the milled rims, even on a cold stand.
		reflection += vec3(.058,.074,.096) * (.08+.89*metallic)
				* (.21+.79*axial) * (1.-.72*ignition);
		if (kind==9) light *= 1.56;
	}
	EMISSION = radiation+reflection+light;
}
