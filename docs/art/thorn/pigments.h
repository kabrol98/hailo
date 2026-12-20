// Object-space pigment and relief for the Thorn. All colour values are linear.
// Cleftcrest, Cragback, Needlewing, Reedcall and Bellmaw, in build order.
struct Livery {
    V skin, under, enamel, sun, light;
    float scale, shoulder;
};
constexpr Livery live[] = {
    {{.093f,.048f,.041f}, {.295f,.151f,.099f}, {.017f,.061f,.092f}, {.037f,.155f,.148f}, {1.f,.032f,.31f}, 1.f,1.43f},
    {{.091f,.068f,.047f}, {.31f,.19f,.079f}, {.022f,.032f,.024f}, {.157f,.17f,.038f}, {.38f,.98f,.036f}, .64f,2.08f},
    {{.129f,.046f,.069f}, {.34f,.158f,.142f}, {.046f,.028f,.092f}, {.156f,.134f,.249f}, {1.f,.033f,.011f}, 1.14f,1.72f},
    {{.111f,.038f,.026f}, {.351f,.153f,.061f}, {.011f,.066f,.06f}, {.048f,.241f,.188f}, {.024f,.966f,.684f}, 1.28f,1.12f},
    {{.103f,.041f,.023f}, {.284f,.131f,.055f}, {.066f,.017f,.035f}, {.303f,.032f,.063f}, {1.f,.368f,.026f}, .82f,1.69f},
    // The five apex forms use the same microstructure at their own world scales.
    {{.108f,.038f,.049f}, {.422f,.124f,.101f}, {.04f,.012f,.036f}, {.246f,.046f,.099f}, {1.f,.113f,.254f}, .35f,3.04f},
    {{.025f,.046f,.079f}, {.103f,.236f,.275f}, {.017f,.069f,.135f}, {.234f,.573f,.675f}, {.08f,.695f,1.f}, .62f,2.15f},
    {{.132f,.036f,.038f}, {.409f,.152f,.076f}, {.021f,.019f,.079f}, {.084f,.088f,.124f}, {1.f,.097f,.009f}, .17f,12.93f},
    {{.074f,.029f,.047f}, {.27f,.071f,.089f}, {.01f,.024f,.038f}, {.074f,.113f,.171f}, {1.f,.164f,.019f}, .133f,11.13f},
    {{.066f,.033f,.079f}, {.196f,.069f,.173f}, {.025f,.017f,.084f}, {.148f,.064f,.312f}, {.675f,.11f,.978f}, .239f,20.37f},
};

Surface cutis(Sample s) {
    const auto &l = live[palette-1];
    V p = s.p*l.scale, side = {p.x, fabsf(p.y),p.z};
    float cloud = grain(p*8), dust = noise(p*219), grit = noise(p*447);
    // Tiled pebble scales break up into longitudinal tendons on the flank.
    float tendon = smooth(.06f,.57f,side.y + .087f*cloud);
    V q = side + V{noise(p*17),noise(side*19),noise(p*21)}*.009f;
    auto tile = cells(q*V{95.f,104.f,108.f-46*tendon});
    float pore = smooth(.54f,.72f,dust+.25f*grit);
    float gap = 1-smooth(.002f,.123f,tile.edge);
    float pebble = (1-gap)*(.54f+.46f*tile.id);
    float flow = p.z +.41f*p.x-.38f*side.y;
    float ridge = sinf(278*flow+4*cloud+.67f*noise(q*86));
    float fold = gauss((sinf(66*flow+2.7f*cloud)+.05f*dust)*6);
    float belly = smooth(.03f,.84f,s.n.x*.69f-s.n.z*.43f+.24f*cloud-.87f*side.y);
    float bands = smooth(.19f,.89f,sinf(29*q.z+8*q.x-12*side.y+cloud*2.27f)+.55f*cloud);
    float spots = smooth(.27f,.9f,noise(q*45)+.55f*cloud);
    V c = mix(l.skin, l.under, sat(belly*.93f+.48f*spots));
    c = c * (1+.39f*cloud+.27f*dust+.12f*grit-.43f*bands-.24f*pore-.16f*gap+.25f*pebble+
             .089f*ridge-.23f*fold+.67f*clamp(s.bend,-.68f,.51f));
    // Sporadic run of pale flank scales.
    c = mix(c,l.under,smooth(.84f,.992f,tile.id)*pebble*tendon*.82f);
    if (palette==5) {
        float angle=atan2f(p.x,p.y);
        float roots=gauss(sinf(28*angle+4*cloud+q.z*5)*3.8f);
        c=c*(.58f+.57f*roots+.29f*p.z);
        c=mix(c,V{.044f,.044f,.016f},.49f*smooth(.37f,.05f,s.p.z+.13f*dust));
        fold+=2.27f*roots;
    }
    float h = (.00088f*pebble-.00022f*gap+.00023f*dust+.000093f*grit-.00048f*pore+
               .00045f*ridge*tendon-.00121f*fold)/l.scale;
    return {c,.493f-.082f*pebble+.065f*cloud+.046f*dust,0,h};
}

void glaze(Surface &mat, Sample s, int finish) {
    const auto &l = live[palette-1];
    if (finish == Amber) {
        mat.color = l.light;
        if (palette>=6) {
            V p=s.p*l.scale;
            auto sac=cells(p*47);
            float vein=1-smooth(.007f,.113f,sac.edge);
            float c=sat(.693f+.24f*grain(p*23)+.29f*noise(p*227)-.388f*vein+.17f*sac.id);
            V light=palette==6?V{.53f,.996f,.103f}:palette==9?V{1.f,.288f,.03f}:l.light;
            if (palette==10) light=V{1.f,.102f,.422f};
            if (palette==8 && s.p.z<5) light=V{.274f,.414f,1.f};
            mat.color=light*(.083f+.968f*c*c);
            mat.rough=.26f+.117f*vein;
        } else if (palette>=4) {
            // Resonate through semi-opaque, vascular membranes. The fixed
            // weak point is red, independent of the amber feeding parts.
            auto cell=cells(s.p*27);
            float vein=1-smooth(.006f,.12f,cell.edge);
            float c=sat(.538f+.343f*grain(s.p*18)+.22f*noise(s.p*154)-.325f*vein);
            mat.color=palette==4?mix(V{.004f,.038f,.061f},V{.063f,.72f,.45f},c*c)
                                :mix(V{.102f,.005f,.003f},V{1.f,.143f,.046f},c*c);
            mat.rough=.327f+.068f*vein;
        } else if (palette==1 || palette==2) {
            // Heat-stained glass around the weapon cells.
            mat.color=mat.color*(.79f+.14f*grain(s.p*33)+.1f*cosf(s.p.x*154.f));
        }
    } else if (finish == Lumen || finish == Iris) {
        float k = mat.color.x;
        mat.color = l.light*k+V{1.f,.87f,.62f}*(.26f*k*k);
    } else if (finish == Shell || finish == Ridge) {
        V p=s.p*l.scale;
        float t=s.g.x, u=fabsf(s.g.y), v=grain(p*13), tide=noise(p*39);
        float border = finish==Shell ? sat(s.g.z) : 0;
        float copper = smooth(.015f,.17f,mat.color.x-mat.color.y);
        float fade=sat(.21f+.51f*t+.26f*v+.2f*border+.18f*tide);
        // Concentric tide marks, countershading and individual chipped margins.
        V pigment=mix(l.enamel,l.sun,fade);
        float stripe=gauss((t+.17f*u*u+.036f*v+.012f*tide-.86f)/.047f);
        float edge=gauss((t+.17f*u*u+.029f*v-.771f)/.011f);
        float dapple=smooth(.35f,.79f,v+.83f*tide-.27f*border);
        pigment=pigment*(1-.41f*stripe+.37f*edge+.53f*dapple);
        if (palette==3) {
            float pearl=smooth(.55f,.79f,t+.18f*u+.18f*v);
            pigment=mix(pigment,V{.722f,.651f,.518f},.88f*pearl);
        }
        if (palette==2) {
            float lichen=smooth(.39f,.83f,.43f*v+.52f*tide+.27f*s.n.z+.23f*noise(p*103));
            pigment=mix(pigment,V{.354f,.338f,.128f},lichen);
        }
        if (palette==7) {
            auto ice=cells(p*19);
            float crystal=smooth(.17f,.71f,.32f*v+.36f*tide+.52f*s.n.z+.36f*border+.19f*ice.id);
            pigment=mix(pigment,V{.65f,.862f,.974f},crystal);
            pigment=pigment*(1+.29f*gauss(ice.edge*22));
            mat.rough=.213f+.32f*crystal;
        }
        if (palette==6 || palette==8 || palette==9 || palette==10) {
            float streak=gauss((t+.41f*u+.08f*v-.74f)/.041f);
            V tint = palette==9?V{.258f,.128f,.044f}:V{.49f,.326f,.139f};
            pigment=mix(pigment,tint,.39f*streak+.61f*border);
        }
        float broken=gauss((p.z+.56f*p.x+.23f*p.y-.95f*l.scale*l.shoulder+.005f*tide)/.0049f);
        if(s.p.y<0) pigment=mix(pigment,V{.54f,.39f,.22f},.52f*broken);
        mat.color=mix(pigment*(.42f+6.1f*mat.color.y),mat.color*1.15f,copper);
        mat.rough=clamp(mat.rough-.053f*fade,.22f,.79f);
    }
}
