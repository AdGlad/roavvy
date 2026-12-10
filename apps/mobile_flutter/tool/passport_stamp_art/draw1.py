from lib import *
AR="Geeza Pro, Al Nile"; NK="Baghdad, Geeza Pro"; SER='Times New Roman'; NAR='Arial Narrow'; CJ='Songti TC'
G1='genuine'; AD='adapted'
# Cambodia
def kh(entry):
    if entry:
        b=R(6,6,808,548,70,7)+R(62,62,696,436,34,7)
        rep='CAMBODIA IMMIGRATION '
        b+=P('M60 50H760','IMMIGRATION CAMBODIA IMMIGRATION',35,fit=670)+P('M770 62V498',rep.strip(),35,fit=420)
        b+=P('M760 510H60','IMMIGRATION CAMBODIA IMMIGRATION',35,fit=670)+P('M50 498V62',rep.strip(),35,fit=420)
        for s,x in(('CAMBODIA',100),('IMMIGRATION',720)):
            st=330/(len(s)-1)
            b+=''.join(T(c,x,130+i*st,32) for i,c in enumerate(s))
        b+=G(ANGKOR,410,118,.95)+T('POI PET',410,194,36)+T('PERMITTED',410,234,36,ls=3)
        b+=T('UNTIL',196,414,36)+R(262,374,400,52,0,5)+T('CODE:',200,474,36)+L(270,472,560,472,5,'0 12')+T('18',606,474,36)
        return 820,560,b,(410,310,74)
    b=E(410,280,402,272,7)+E(410,280,340,212,7)
    b+=P(arc(410,280,357,229,-269,89.9),'CAMBODIA IMMIGRATION '*4,36,off='0%',a='start',fit=1850)
    b+=P(arc(410,280,292,166,186,246),'CAMBODIA',36)+P(arc(410,280,292,166,292,356),'IMMIGRATION',34)
    b+=G(ANGKOR,410,132,.8)+T('POI PET',410,200,34)+T('DEPARTED',410,236,34,ls=2)
    b+=T('CODE:',270,408,36)+L(336,406,500,406,5,'0 12')+T('18',540,408,36)
    return 820,560,b,(410,312,74)
for e in(1,0):
    w,h,b,d=kh(e); add('cambodia-kh-'+('entry' if e else 'exit'),w,h,b,d,G1,'kh_0' if e else 'kh_1')
# Hong Kong
b=R(6,6,708,468,0,7)+R(22,22,676,436,0,4)+''.join(T('2191',x,58,30,400) for x in(78,642))
b+=T('香',222,106,72,700,CJ)+T('港',498,106,72,700,CJ)+G(FLOWER,360,98,1.05)+T('HONG',196,166,50,400,SER,ls=3)+T('KONG',524,166,50,400,SER,ls=3)
b+=R(90,188,540,132,0,6)+T('(2191)',360,366,36,400)+T('IMMIGRATION',360,428,52,400,SER,ls=5)
add('hong-kong-hk-entry',720,480,b,(360,254,82),G1,'hk_2')
b=E(330,330,322,None,7)+E(330,330,306,None,4)
b+=T('香',214,132,64,700,CJ)+T('港',446,132,64,700,CJ)+G(FLOWER,330,112,.92)+T('HONG KONG',330,222,54,400,SER,ls=4)
b+=R(64,252,532,122,0,6)+T('出 (1035) 境',330,428,46,700,CJ)+T('DEPARTED',330,482,46,400,SER,ls=4)+P(arc(330,330,280,280,150,30,0),'IMMIGRATION',48,400,SER,ls=10)
add('hong-kong-hk-exit',660,660,b,(330,313,80),G1,'hk_1')
# St Kitts & Nevis
for e in(1,0):
    b=R(6,6,888,468,0,8)+T("R. L. BRADSHAW INT'L AIRPORT",450,72,47,fit=780)+T('ST. CHRISTOPHER & NEVIS',450,126,47,fit=650)+T('(ENTRY PERMIT)' if e else '(DEPARTURE)',450,178,46)
    b+=T('4',70,290,62)+T('4',830,290,62)+T('STAY NOT TO EXCEED 31 DAYS FROM',450,360,39,fit=800)+T('DATE ABOVE.',450,406,39)+T('EMPLOYMENT PROHIBITED',450,452,39)
    add('saint-kitts-and-nevis-kn-'+('entry' if e else 'exit'),900,480,b,(450,262,88),G1 if e else AD,'kn_0')
# Mauritania
for e in(1,0):
    b=''
    for i,(f,a) in enumerate([('RIM  MIPT','ج . إ . م'),('DGSN','الإدارة العامة للأمن الوطني'),('DRS Trarza','الإدارة الجهوية للأمن بالترارزة'),('Bac Rosso','معدية روصو'),("Vu à l'entrée" if e else 'Vu à la sortie','دخول' if e else 'خروج')]):
        y=[70,130,190,250,418][i]; b+=T(f,50,y,46,a='start')+T(a,850,y,42,700,AR,a='start',extra='direction="rtl"')
    b+=T('Sous le N°',50,478,46,a='start')+L(310,476,600,476,5,'0 12')+T('تحت الرقم',850,478,42,700,AR,a='start',extra='direction="rtl"')+T('Chef de Poste',50,538,46,a='start')+T('رئيس المركز',850,538,42,700,AR,a='start',extra='direction="rtl"')
    b+=R(6,6,888,558,0,7)
    add('mauritania-mr-'+('entry' if e else 'exit'),900,570,b,(450,326,84),AD,'mr_1')
# Norfolk Island
crest=S_('<path d="M-34-20H34V14C34 40 14 52 0 60C-14 52-34 40-34 14Z"/><path d="M-34 8L0-12L34 8"/>',5)+'<path d="M0-12L8 8H-8ZM0 2L14 26H-14ZM0 18L18 46H-18Z"/>'+S_('<path d="M-40 62C-70 62-76 30-58 8C-70-8-62-34-48-36C-44-22-44-8-48 6C-40 24-40 44-40 62Z"/><path d="M40 62C70 62 76 30 58 8C70-8 62-34 48-36C44-22 44-8 48 6C40 24 40 44 40 62Z"/><path d="M-70 74C-30 62 30 62 70 74L64 92C30 80-30 80-64 92Z"/><path d="M-26-26C-26-44 26-44 26-26Z"/>',5)+'<path d="M0-96L16-70H8L22-48H-22L-8-70H-16Z"/>'
b=S_('<path d="M300 8Q330-2 372 8Q400 18 420 50L652 450Q676 500 630 522L380 628Q340 644 300 628L48 522Q2 500 26 450L252 50Q272 16 300 8Z"/>',8)
b+=G(crest,338,150,1.12)+T('NORFOLK ISLAND',339,478,58,400,fit=510)+T('5',339,540,56,400)+P('M150 530Q339 672 528 530','CUSTOMS',50,400,ls=6)
for k in('entry','exit'): add('norfolk-island-nf-'+k,678,646,b,(339,350,62),G1,'nf_0')
# Saint Pierre & Miquelon
for e in(1,0):
    b=S_('<path d="M130 8H670Q694 8 704 32L794 262L704 510Q696 532 672 532H128Q104 532 96 510L8 262L96 32Q104 8 130 8Z"/>',8)
    b+=T('Outre•Mer',118,78,56,700,'Arial','start',extra='font-style="italic"')+T('F',112,142,56,a='start')+T('975',300,142,60,extra='font-style="italic"',a='start')
    b+=R(424,34,256,104,6,6)+G(PLANE_SIDE,552,86,1.12)+G(arrow(e),150,430,1)+T('ST-P. POINTE BLANCHE',462,424,48,700,NAR,fit=470)+T('002',470,490,54)
    add('saint-pierre-and-miquelon-pm-'+('entry' if e else 'exit'),802,540,b,(400,252,92),G1,'pm_0' if e else 'pm_1')
# Romania
for e in(1,0):
    b=R(8,8,784,524,0 if e else 60,9)
    b+=''.join(f'<circle cx="{116+66*math.cos(i*math.pi/6):.1f}" cy="{102+66*math.sin(i*math.pi/6):.1f}" r="8"/>' for i in range(12))+T('RO',116,122,56)
    b+=R(456,44,286,112,0,6)+G(PLANE_SIDE,599,100,1.2)+G(arrow(e),118,436,1.1)+T('BUCUREŞTI H.C.',480,426,58,700,NAR,fit=400)+T('A 039' if e else 'A 042',480,494,58,700,NAR)
    add('romania-ro-'+('entry' if e else 'exit'),800,540,b,(400,280,98),G1,'ro_0' if e else 'ro_1')
# Saudi Arabia
for e in(1,0):
    AP='مطار الملك عبدالعزيز الدولي'
    b=E(450,240,442,232,8) if e else R(8,8,884,464,40,8)
    b+=T(AP,450,104,66 if e else 74,700,NK)+R(148,136,586,190,0,7)+G(PLANE_TOP,80 if e else 78,232,.82,0 if e else -30)+G(PALM,812,206,.92)+T('K.S.A',812,300,28)
    if e: b+=T('ENTRY',316,396,58,400)+T('دخول',520,396,66,700,NK)+T('2231',158,384,42,400,rot=24)+T('٢٢٣١',700,388,46,400,AR,rot=-22)
    else: b+=T('9008',130,420,62,400)+T('EXIT',300,420,62,400)+T('خروج',500,420,76,700,NK)+T('٩٠٠٨',760,420,62,400,AR)
    add('saudi-arabia-sa-'+('entry' if e else 'exit'),900,480,b,(441,231,88),G1,'sa_0' if e else 'sa_1')
# Solomon Islands
b=R(8,8,804,534,0,9)+T('SOLOMON ISLANDS',410,84,62,400,fit=500)+T('Permitted to enter and remain',410,144,46,400,fit=550)
for s,x in(('EMPLOYMENT',66),('PROHIBITED',754)): b+=''.join(T(c,x,84+i*47,44,400) for i,c in enumerate(s))
b+=T('until',120,372,44,400,a='start')+L(214,370,690,370,5,'0 12')+L(124,432,690,432,5,'0 12')+T('IMMIGRATION (HIA-03)',410,500,52,400,fit=550)
add('solomon-islands-sb-entry',820,550,b,(410,246,84),G1,'sb_0')
b=E(330,330,322,None,6)+E(330,330,304,None,4)+P(arc(330,330,244,244,125,415),'SOLOMON ISLANDS IMMIGRATION (HIA-02)',50,400,fit=1200)+T('DEPARTED',330,232,56,400,ls=2)+L(190,436,470,436,5,'0 12')
add('solomon-islands-sb-exit',660,660,b,(330,330,66),G1,'sb_1')
# Sierra Leone
for e in(1,0):
    b=S_('<path d="M400 14L788 690H12Z"/><path d="M400 176L628 590H172Z"/>',11)
    b+=P('M88 660L384 144','IMMIGRATION',46,ls=8)+P('M416 144L712 660','OFFICER',46,ls=18)+T('IN' if e else 'OUT',400,440,76,400,SER)+T('KAMBIA',400,662,52,ls=26)
    add('sierra-leone-sl-'+('entry' if e else 'exit'),800,700,b,(400,528,58),G1 if not e else AD,'sl_1')
# Senegal
for e in(1,0):
    b=R(8,8,804,534,0,8)+T('REPUBLIQUE DU SENEGAL',410,64,50,fit=750)+T('MINT-DGPN-DPAF',410,112,42,ls=3)+T('Secteur Frontalier de Ziguinchor',410,158,40,fit=740)
    b+=R(112,180,596,212,0,6)+star(60,290,32)+star(760,290,32)+T('Poste Frontalier de MPACK',410,444,44,fit=750)+T("Vu à l'Entrée" if e else 'Vu à la Sortie',410,516,68,fit=660)
    add('senegal-sn-'+('entry' if e else 'exit'),820,550,b,(410,286,90),G1 if e else AD,'sn_0' if e else 'sn_1')
# South Africa entry
b=R(6,6,838,538,0,5)+R(18,18,814,514,0,4)+T('OR TAMBO INTERNATIONAL AIRPORT',410,78,48,400,NAR,fit=740)+T('REPUBLIC OF SOUTH AFRICA',410,138,48,400,NAR,fit=580)+T('ENTRY (532)',410,198,48,400,NAR,fit=240)
b+=G(PLANE_TOP,90,282,1.0,24)+'<rect x="818" y="176" width="32" height="176" fill="#fff"/>'+T('532',798,264,66,400,rot=90)
b+=T('VALID UNTIL',44,412,46,400,NAR,'start')+L(270,410,790,410,6,'0 13')+T('CONDITIONS',44,492,46,400,NAR,'start')+L(270,490,790,490,6,'0 13')
add('south-africa-za-entry',850,550,b,(450,284,86),G1,'za_0')
# Samoa exit
b=R(8,8,784,544,54,8)+T('GOVERNMENT OF SAMOA',400,80,48,400,fit=620)+T('Immigration Act 2004',400,134,44,400)+T('Faleolo International Airport',400,188,46,400,fit=620)+R(90,214,620,124,0,7)+T('DEPARTED',400,438,92,900,fit=560)+T('Immigration Officer',60,510,42,400,a='start')+L(430,508,740,508,5,'0 12')
add('samoa-ws-exit',800,560,b,(400,276,84),G1,'ws_0')
