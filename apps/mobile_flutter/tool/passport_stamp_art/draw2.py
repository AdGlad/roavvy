from lib import *
AR="Geeza Pro, Al Nile"; SER='Times New Roman'; NAR='Arial Narrow'; G1='genuine'; AD='adapted'
CAR=S_('<path d="M-96 18V-2C-80-10-58-10-46-12C-30-34-10-38 14-38C38-38 50-26 62-10C80-8 94-4 96 4V18H74M-74 18H-96M-34 18H34"/><circle cx="-54" cy="18" r="19"/><circle cx="54" cy="18" r="19"/><path d="M-36-12H50M8-36V-12"/>',5)
# Montserrat shamrock
for e in(1,0):
    b=S_('<path d="M296 366L206 196C176 140 196 30 290 22C340 18 376 42 400 74C424 42 460 18 510 22C604 30 624 140 594 196L504 366C560 320 640 296 700 320C790 356 800 470 764 540C800 620 750 740 640 742C540 742 480 690 430 640V748H370V640C320 690 260 742 160 742C50 740 0 620 36 540C0 470 10 356 100 320C160 296 240 320 296 366Z"/><path d="M254 284H546M38 590H762"/>',9)
    b+=T('ENTERED' if e else 'DEPARTED',400,134,44,900,SER,fit=250)+T('MONTSERRAT',400,180,44,900,SER,fit=350)+T('AND',400,336,40,900,SER)+T('REMAIN UNTIL' if e else 'IMMIGRATION',400,436,52,900,SER,fit=460)+T('Immigration Officer',400,800,48)
    if e: b+=L(150,530,650,530,5,'0 12')
    else: b=b.replace('>AND<','>FROM<')+T('CONTROL',400,516,52,900,SER,fit=300)
    if not e: b=b.replace('>FROM<','><')
    add('montserrat-ms-'+('entry' if e else 'exit'),800,816,b,(400,234,44),G1 if e else AD,'ms_0')
# Sint Maarten
isl=S_('<path d="M-60-6L-40-20L-34-6L-18-14L-8-40L10-34L24-44L44-30L50 2L40 10L46 30L22 44L10 30L-6 36L-18 16L-40 18Z"/>',5)
arms=S_('<path d="M-30-30H30V4C30 26 12 36 0 42C-12 36-30 26-30 4Z"/><path d="M-44 14C-44 44-20 60 0 62C20 60 44 44 44 14"/><path d="M-16 8V-12H16V8M0-12V-22M-22 8H22"/><path d="M-14-30C-14-46 14-46 14-30"/>',5)
b=R(8,8,884,544,0,8)+G(isl,90,86,1.15)+T('SINT MAARTEN',470,78,66,fit=560)+T('IMMIGRATION & BORDER PROTECTION',470,122,36,400,fit=580)+T('ARRIVAL DATE',470,178,56,400,SER,ls=3)
b+=G(arms,822,108,1.1)+T('11',90,224,60,400,SER)+R(26,250,150,212,0,6)+T('ENTRY',101,296,36)+R(40,330,40,36,0,5)+T('AIR',92,362,34,400,a='start')+R(40,400,40,36,0,5)+T('SEA',92,432,34,400,a='start')
b+=R(760,290,112,104,0,6)+T('11',816,362,62,400,SER)+L(200,470,888,470,7)+L(200,470,200,548,7)+T('EMPLOYMENT PROHIBITED',544,530,50,fit=620)
add('sint-maarten-sx-entry',900,560,b,(466,320,94),G1,'sx_0')
b=E(350,350,340,None,12)+P(arc(350,350,262,262,208,332),'SINT MAARTEN',66)+T('DEPARTURE DATE',350,244,56,900,SER,fit=520)+T('EXIT',350,470,96)+T('2 ZH PB',350,540,54)+P(arc(350,350,320,320,172,8,0),'IMMIGRATION & BORDER PROTECTION',47,fit=900)
add('sint-maarten-sx-exit',700,700,b,(350,322,88),G1,'sx_1')
# Saint Vincent
b=R(8,8,884,534,0,7)+T('ST. VINCENT & THE GRENADINES',450,80,54,fit=820)+T('ENTRY BY AIR/SEA',450,146,54)+T('31',100,284,56,400)+T('31',800,284,56,400)+T('ADMITTED UNTIL:',36,416,44,a='start')+L(418,416,864,416,5)+T('EMPLOYMENT PROHIBITED',450,504,58,fit=780)
add('saint-vincent-vc-entry',900,550,b,(450,264,94),G1,'vc_0')
b=E(350,350,342,None,6)+E(350,350,326,None,4)+P(arc(350,350,264,264,188,352),'DEPARTURE BY AIR/SEA',50,400,extra if False else 'Arial',fit=640) if False else E(350,350,342,None,6)+E(350,350,326,None,4)+P(arc(350,350,264,264,188,352),'DEPARTURE BY AIR/SEA',50,fit=660)+P(arc(350,350,302,302,172,8,0),'ST. VINCENT & THE GRENADINES',46,fit=800)
b+=T('29',350,224,56)+T('29',350,504,56)+S_('<path d="M186 284L236 178Q248 150 284 152L440 172M514 416L464 522Q452 550 416 548L260 528"/>',8)
add('saint-vincent-vc-exit',700,700,b,(350,350,88),G1,'vc_1')
# Chad exit
b=R(300,8,592,344,0,8)+T('POSTE POLICE FRONTALIÈRE',596,66,42,400,fit=550)+T('DE N’GUELI',596,116,44,400)+T('Sortie le',330,284,44,400,a='start')+L(510,282,864,282,5,'0 12')+T('Le Chef de Poste',596,334,42,400)
b='<g>'+E(166,180,158,None,7)+E(166,180,96,None,5)+P(arc(166,180,112,112,172,368),'REPUBLIQUE DU TCHAD',29,fit=340)+P(arc(166,180,138,138,146,34,0),'POLICE NATIONALE',27,fit=240)+star(166,180,54)+'</g>'+b.replace('<rect x="300"','<rect x="336"').replace('width="592"','width="556"').replace('x="596"','x="614"').replace('textLength="550"','textLength="520"').replace('x="330"','x="360"').replace('x1="510"','x1="540"')
add('chad-td-exit',900,360,b,(614,188,76),G1,'td_0')
# Djibouti exit
b=R(10,10,880,540,56,14)+T('République de Djibouti',450,88,60)+T('Police des Frontières et',450,150,52)+T("de l'Immigration",450,208,52)+R(130,234,640,138,0,12)+T('A',76,328,72)+T('SORTIE',450,446,64)+T('Aéroport International de Djibouti',450,510,48,fit=780)
add('djibouti-dj-exit',900,560,b,(450,303,92),G1,'dj_0')
# Schengen-style exits
def eu(name,label,l1,l2,icon,ref,stars=True,fit=None):
    b=R(8,8,784,524,60,9)+(''.join(star(116+68*math.sin(i*math.pi/6),102-68*math.cos(i*math.pi/6),11) for i in range(12)) if stars else E(116,102,70,None,6))+T(label,116,122,54)
    b+=R(456,44,286,112,0,6)+G(icon,599,100 if icon is PLANE_SIDE else 106,1.15)+G(arrow(0),118,436,1.1)+T(l1,490,426,56,700,NAR,fit=fit)+T(l2,490,492,56,700,NAR)
    add(name,800,540,b,(400,280,98),G1,ref)
eu('greenland-gl-exit','DK','KALAALLIT NUNAAT','F 162',PLANE_SIDE,'gl_0',fit=500)
eu('slovenia-si-exit','SI','RIGONCE','E 002',CAR,'si_0')
eu('moldova-md-exit','MD','GIURGIULEŞTI-G','R 028 S',CAR,'md_0',stars=False,fit=440)
# Cuba exit
b=R(160,14,560,86,43,7)+T('REPÚBLICA DE CUBA',440,76,50,700,NAR,fit=480)+T('294',72,82,58,400)+L(806,20,806,96,7)+L(768,58,844,58,7)
b+=''.join(f'<circle cx="{x}" cy="{y}" r="6"/>' for x,y in [(780,130),(812,122),(836,140),(796,154),(822,166),(780,356),(812,366),(838,352),(796,386),(824,396)]+[(200+i*58,404+(i%2)*14) for i in range(10)]+[(200+i*58,512+(i%2)*14) for i in range(10)])
b+=E(808,258,66,None,6)+E(808,258,42,None,5)+S_('<path d="M780 262Q794 238 808 258T836 254"/>',6)
b+=S_(''.join(f'<path d="M78 250L{78+84*math.sin(math.radians(a)):.0f} {250-110*math.cos(math.radians(a)):.0f}"/>' for a in(-40,-20,0,20,40,140,160,180,200,220)),6)+star(78,250,40)+S_('<path d="M78 470C40 400 20 420 24 470C28 510 56 520 78 490C100 520 128 510 132 470C136 420 116 400 78 470ZM78 440V510"/>',6)
b+=T('JOSÉ MARTÍ',460,486,56,fit=330)+T('294',820,500,58)
add('cuba-cu-exit',890,540,b,(436,262,94),G1,'cu_0')
# Greece entry
b=R(8,8,804,524,0,10)+T('ΑΕΡΟΛΙΜΕΝΑΣ',410,98,76,fit=680)+T('ΑΘΗΝΩΝ',410,180,72,ls=10)+T('13',84,478,78)+T('ΕΙΣΟΔΟΣ',410,478,78,ls=4)+T('13',736,478,78)
add('greece-gr-entry',820,540,b,(410,298,104),G1,'gr_0')
# Mali
for e in(1,0):
    b=R(8,8,884,504,40,7)+L(8,152,892,152,6)+L(8,356,892,356,6)+T('RM',110,108,80,400)+T('Aéroport International',556,72,56,400,fit=600)+T('Bamako - Sénou',556,130,56,400)
    b+=S_('<path d="M60 396L110 434L60 472"/>' if e else '<path d="M110 396L60 434L110 472"/>',9)+R(460,376,376,114,0,6)+T('ENTRÉE' if e else 'SORTIE',648,456,64,400,ls=4)
    add('mali-ml-'+('entry' if e else 'exit'),900,520,b,(450,254,100),AD if e else G1,'ml_1')
# Turkmenistan entry
b=R(8,8,884,484,0,9)+S_('<path d="M92 30A40 40 0 1 1 92 106A46 46 0 0 0 92 30Z"/>',6)+''.join(star(x,y,9) for x,y in((50,44),(70,66),(46,78),(66,96),(44,104)))+T('TÜRKMENISTAN',460,88,70,fit=560)+R(146,116,616,262,0,8)+'<g><rect x="40" y="212" width="70" height="70"/><rect x="40" y="212" width="70" height="70" transform="rotate(45 75 247)"/></g><circle cx="75" cy="247" r="20" fill="#fff"/><path d="M860 200V294L786 247Z"/>'+T('ARTYK 05',460,460,68,ls=4)
add('turkmenistan-tm-entry',900,500,b,(454,247,90),G1,'tm_0')
# Kuwait entry
def scal(x,y,w,h,n,m):
    d=f'M{x} {y}';sx,sy=w/n,h/m
    for i in range(n): d+=f'q{sx/2:.2f}-16 {sx:.2f} 0'
    for i in range(m): d+=f'q16 {sy/2:.2f} 0 {sy:.2f}'
    for i in range(n): d+=f'q{-sx/2:.2f} 16 {-sx:.2f} 0'
    for i in range(m): d+=f'q-16 {-sy/2:.2f} 0 {-sy:.2f}'
    return S_(f'<path d="{d}Z"/>',5)
TOW='<path d="M-30 50V-10M0 50V-30M30 50V10" stroke="#000" stroke-width="7"/><path d="M-30-60L-25 0H-35ZM0-74L5-20H-5Z"/><circle cx="-30" cy="4" r="13"/><circle cx="-30" cy="-22" r="8"/><circle cx="0" cy="-6" r="13"/><path d="M30-40L35 50H25Z"/><rect x="-46" y="46" width="92" height="7"/>'
LEAF=''.join(f'<path transform="rotate({a})" d="M0 0C12-16 14-40 0-58C-14-40-12-16 0 0Z"/>' for a in(-100,-65,-30,5,40,75,110))
FALC='<path d="M-10-66C26-70 48-46 44-12C42 14 52 40 60 60H-34C-20 44-26 22-40 12L-62 18C-60-4-46-14-38-22C-36-48-28-62-10-66Z"/><circle cx="-8" cy="-28" r="7" fill="#fff"/>'
b=scal(18,18,864,664,24,18)+R(66,66,768,568,26,5)
b+=P('M80 56H820','STATE OF KUWAIT  •  STATE OF KUWAIT  •  STATE OF KUWAIT',28,fit=730)+P('M820 644H80','STATE OF KUWAIT  •  STATE OF KUWAIT  •  STATE OF KUWAIT',28,fit=730)+P('M844 84V616','STATE OF KUWAIT  •  STATE OF KUWAIT',28,fit=510)+P('M56 616V84','STATE OF KUWAIT  •  STATE OF KUWAIT',28,fit=510)
b+=T('109',132,130,44,400)+T('109',768,130,44,400)+T('دولة الكويت',450,128,60,700,AR)+G(LEAF,252,226,.95)+G(TOW,450,214,.92)+G(CAR,648,216,.9)
b+=T('109',92,500,36,400,a='start')+T('Arrival',172,500,40,a='start')+T('Al-Abdali',92,550,40,a='start')+T('Border',92,600,40,a='start')+G(FALC,440,540,1.05)+T('وصول',236,452,42,700,AR)
b+=T('State of Kuwait',672,500,38,fit=270)+T('منفذ العبدلي',672,560,48,700,AR)+T('109',780,612,36,400)
add('kuwait-kw-entry',900,700,b,(450,362,96),G1,'kw_0')
