ARf=dict(f=AR,w=700)
D(0,sw((15,10,285,32),'АҦСНЫ АҲӘЫНҬҚАРРА',f="'Arial Unicode MS'",cap=1),lift(260,50,268,59),note='Abkhaz country name spelled properly; stray mark removed.',spell='АПСНЫ АХЪЫНТКАРРА → АҦСНЫ АҲӘЫНҬҚАРРА',flag='The third line starts with "ЖЭ", which I could not make sense of. Keep it or drop it?')
D(1,er(274.3,143,289,170),frame(5,5,292.5,181.5,5),note='Stray stroke after ИНГУР removed; frame redrawn cleanly.',spell='ИНГУРІ → ИНГУР')
D(3,er(303,68,360,186),el(178.7,125,(173.3,120.4),-30,35),tx((308,90,324,160),'ENTRY',rot=90,sk=3.6),
  er(130,60,232,97.5),ln(76,99,287,99,4),tx((140,66,218,92),'UAE',sk=8),
  at('دولة الإمارات العربية المتحدة',178.6,125,(130,88),207,333,band=26,maxs=110,f=AR,w=700,span=(210,330)),ab('مطار دبي الدولي',178.6,125,(120,84),25,155,band=26,maxs=110,f=AR,w=700),
  note='Arabic redrawn (United Arab Emirates, Dubai International Airport), "UAe" made UAE, ENTRY moved inside the border.',kind='redrawn',spell='UAe → UAE; Arabic country and airport names',flag='I dropped the word "VISTO": it ran into the border and does not belong there. OK?')
D(4,lift(285,90,315,152),tx((292,97,311,147),'EXIT',rot=90,sk=4),er(64,90,272,142),sv(R(68,95.5,201,40,0,3.4)),
  at('دولة الإمارات العربية المتحدة',169,112.6,(125,76),207,333,band=26,maxs=110,f=AR,w=400,span=(210,330)),lift(110,55,235,94),tx((122,61,226,90),'UAE',sk=5.5),ab('مطار دبي الدولي',169,112.6,(115,76),25,155,band=24,maxs=110,f=AR,w=400),
  note='EXT corrected to EXIT, Arabic redrawn, date box levelled.',kind='redrawn',spell='EXT → EXIT; Arabic country and airport names')
D(5,flag='Place name reads "Healtan" (probably Hairatan) and the Dari text is not real words. Needs a real reference.',note='Edges cleaned only; wording untouched.')
D(6,flag='Says "Islamadad" on an Afghan exit stamp, and the Dari text is not real words. Needs a real reference.',note='Edges cleaned only; wording untouched.')
for i in(8,9): D(i,ab('EMPLOYMENT PROHIBITED',174,113.3,(156,92),10,170,band=15),note='PROHHIBITED corrected.',spell='PROHHIBITED → PROHIBITED')
def arm(i,a,b,f): D(i,sw(a,'ՀԱՅԱՍՏԱՆ',f="'Noto Sans Armenian', Mshtakan"),sw(b,'Այրում',f="'Noto Sans Armenian', Mshtakan"),note='Armenian for "Armenia" and "Ayrum" corrected.',spell='Armenian lettering for Armenia and Ayrum',flag=f)
arm(12,(15,8,132,30),(5,150,100,182),'The second Armenian line and the word "VISS" are not real words. Remove them?')
arm(13,(10,8,148,36),(10,172,112,208),'The second Armenian line is not a real word. Remove it?')
D(15,at('MIGRAÇÃO E ESTRANGEIROS',192.5,132.4,113,215,325,band=9,f=DC,maxs=24,span=(228,312),h=12,b=-6,cap=1),er(161,206,240,220),er(155,200,172,222),el(192.5,132.4,100.3,20,160),tx((176,206.5,228,218.5),'LUANDA',sk=1.9),
  note='Top line now matches the entry stamp; LUANDA no longer runs into the laurel.',spell='MEIOS DO ESTRANGEIROS → MIGRAÇÃO E ESTRANGEIROS',kind='redrawn')
D(16,er(222,124,312,153),er(312,124,322,150),er(312,100,322,142),lift(286,106,297,117),sv('<rect x="290" y="109" width="2" height="5.5"/>'),tiny=.2,speck=.3,date=(270,139,15.4),
  note='Lines cleared behind the date so it can be read; longitude mark corrected.',spell="64°16''W → 64°16'W")
D(17,ln(78,72.5,132,72.5),note='Broken date box line closed.')
D(20,lift(214,10,303,76),sv(R(222,20,78,50,0,2.2)),paste('belgium-be-exit',(160,10,290,62),(226,20,298,70)) if 0 else sv(''),paste('armenia-am-exit',(124,158,232,210),(227,27,295,64)),note='Broken train box redrawn.',kind='redrawn')
D(23,er(66,138,170,195),el(114.2,117.8,(75.5,76.7),5,175),ab('SYDNEY AIRPORT 679J',114.2,117.8,91,20,160,band=12,w=400),tx((72,145,157,161),'DEPARTED',sk=2.6,w=400),tx((76,167,153,181),'AUSTRALIA',sk=2.6,w=400),
  note='Lettering levelled and moved clear of the ring.',flag='I dropped the word "VISAS": it ran through the inner ring. OK?',kind='redrawn')
D(25,lift(5,52,30,168),tx((10,76,27,144),'GİRİŞ',rot=-90,sk=3.5),er(86,188.6,112,197),er(8,194,355,214),tx((14,198,347,211),'HEYDƏR ƏLİYEV BEYNƏLXALQ HAVALİMANI',f="'Arial Narrow'",sk=2.6),mv((205,95,268,130),38,0,1),
  note='GİRİŞ (entry) and airport name corrected.',spell='GINİSİH → GİRİŞ; HAVALIMAN → HAVALİMANI',date=(134,111))
D(26,er(28,56,345,63),er(28,151,345,158),er(28,56,38,158),er(337,56,346,158),sv(R(34,60,308,94,0,3)),er(0,0,1,1),mv((115,55,220,152),-87,0,.8),mv((213,90,290,130),29,0,.75),mv((285,85,325,128),8,0,.9),date=(175,108,21),
  note='Compass and arrow moved apart so the date fits.',flag='Bottom line "133 AVİCİTİN ALYİYI YAŞLI LƏNKƏRAN" is not real Azerbaijani apart from Lənkəran. What should it say?')
D(27,sw((12,12,72,36),'БиХ'),lift(182,58,332,76),sw((82,192,198,222),'ИВАНИЦА'),note='Cyrillic spelling corrected.',spell='БжХ → БиХ; ІВАНИЦА → ИВАНИЦА',flag='I dropped "VISITI / VISAS / VISA" under the car: not real wording. OK?')
D(28,sw((18,36,64,62),'БиХ'),note='БиХ corrected.',spell='БІХ → БиХ',flag='Border post reads "ПОЛЈАНИ ПОРЖАНІ", which is not a place I can identify.')
D(31,er(0,0,309,9),er(0,176,309,184),er(0,0,9,184),er(300,0,309,184),sv(R(5,5,299,174,0,2.6)),er(40,36,273,137.6),sv(R(46,40.5,221,95,0,2.8)),note='Worn frame and date box redrawn.')
for_bd=None
D(32,lift(54,70,250,112),lift(10,134,280,152),er(230,122,291,150),er(272,26,291,180),er(236,166,290,181),lift(10,152,290,168),lift(12,32,30,140),tx((24,152,264,164),'HAZRAT SHAHJALAL INTERNATIONAL AIRPORT DHAKA',f="'Arial Narrow'",sk=2.2),tx((275,32,285.5,158),'HAZRAT SHAHJALAL AIRPORT',rot=90,f="'Arial Narrow'",sk=1.8),date=(150,92,29),
  note='Baked date "10 OCT 2022", scribbles and an upside-down line of garbage removed; side text redrawn.',baked='10 OCT 2022',kind='redrawn',flag='I also dropped the left-hand text "DHAD-19-19 DHNHA" because it is not readable wording. OK?')
D(36,mv((85,55,222,110),0,-17,.46),date=(151,98),note='VISA made smaller so the date fits in the box.')
D(38,sw((21,30,53,52),'BG'),note='"B6" corrected to BG.',spell='B6 → BG')
D(39,lift(60,5,220,43),tx((90,9,205,41),'مملكة البحرين',f=AR),sw((60,40,220,63),'KINGDOM OF BAHRAIN',grow=(32,0,32,0)),lift(40,135,210,168),tx((75,134,215,168),'مطار البحرين الدولي',f=AR),mv((40,166,250,186),0,0),note='Country name completed and Arabic corrected.',spell='KINGDOM OF → KINGDOM OF BAHRAIN; Arabic lines',kind='redrawn')
D(40,lift(6,100,28,150),tx((9,106,25,142),'خروج',rot=-90,f=AR),at('مملكة البحرين',123.8,123.4,91,205,335,band=13,maxs=90,f=AR),ab('BAHRAIN INTL. AIRPORT PASSPORTS',123.8,123.4,108.5,19,168,band=8,maxs=22,span=(27,153),b=5,h=10.5),ab('KINGDOM OF BAHRAIN',123.8,123.4,93,12,172,band=9,maxs=22,span=(34,146),b=5,h=12),
  note='BAHHRAIN and PASSSPORTS corrected; Arabic for Kingdom of Bahrain and exit redrawn.',spell='BAHHRAIN → BAHRAIN; PASSSPORTS → PASSPORTS',kind='redrawn',flag='The second Arabic line (under the country name) is not readable. What should it say, or remove it?')
D(41,flag='Bottom text reads "BUREAU GENERAL D D\'ETAT" and "OBRA-MUHWA"; neither is right, and I can\'t be sure of the real wording.',note='Edges cleaned only; wording untouched.')
D(43,sw((55,30,268,50),'D.G.P.N.-D.R.G.S.T'),er(60,157,300,181),tx((76,163,284,176),'AEROPORT DE COTONOU',sk=2.9),mv((108,66,248,160),0,-34,.5),date=(177,131,27),note='Emblem detail restored (it printed as a solid blot). It is smaller and higher, so the airport name and the date are clear.',spell='D.C.P.N.-D.R.O.S.T → D.G.P.N.-D.R.G.S.T (as on the entry stamp)',kind='redrawn')
D(44,lift(90,200,155,222),mv((100,185,146,204),0,0,1) if 0 else sv(''),date=(122.7,211,14),note='Word under the crest removed so the date has a clear space.',flag='It reads "Port d\'arme privée" (private gun permit), not a border stamp. I dropped "privée" to fit the date. Needs a real reference.')
D(46,mv((22,56,292,93),0,-4),mv((138,10,185,58),0,-3,.9),lift(136,90,188,114),tx((147,95,176,105),'LABU',sk=1.8),mv((55,132,262,156),0,3),mv((45,154,262,175),0,1),date=(155,124),note='Spacing opened up for the date.',flag='The Jawi (Arabic script) line is not readable words.')
D(47,sw((65,82,188,102),'UJUNG JALAN'),note='UJUNG JAPAN corrected to UJUNG JALAN.',spell='UJUNG JAPAN → UJUNG JALAN',flag='The Jawi (Arabic script) line is not readable words.')
D(49,sw((68,46,296,63),'MINISTERIO DE GOBIERNO'),lift(5,188,350,213),tx((12,194.5,346,209),'DIRECCION GENERAL DE MIGRACIÓN',cap=1,sk=3.2),note='GOBIEERNO and MIGRACIOŃN corrected.',spell='GOBIEERNO → GOBIERNO; MIGRACIOŃN → MIGRACIÓN')
D(51,r90=-1,date=(125,86),note='Turned the right way up (it was on its side).')
D(52,lift(15,62,310,115),er(1,172,339,192),er(88,134.4,160,192),er(210,150,226,181),ln(4,135.7,336,135.7),ln(221.7,135,221.7,180),ln(4,80,4,182),ln(335.5,80,335.5,182),sv(L(3.1,181,336.4,181,1.9)),note='Baked number and a stray "19" removed; bottom line repaired.',baked='0 0000 00 1 and 19 (number and year, not a full date)',date=(160,87))
D(53,lift(20,70,325,116),note='Baked number under the date removed.',baked='13 031 554 2 (number under the date)',date=(168,94))
D(55,sw((70,52,170,84),'ENTRY'),at('KINGDOM OF BHUTAN',120.5,122.8,(99,102),195,345,band=16,maxs=40,span=(203,337)),note='VTRY and "DOM OF BHUTAN" completed.',spell='VTRY → ENTRY; DOM OF BHUTAN → KINGDOM OF BHUTAN')
D(56,sw((80,46,160,76),'EXIT'),er(sector(116.3,116.5,(0,0),(79,79.5),0,180)),er(150,70,197,150),er(100,74,150,120),el(116.3,116.5,(81.4,81.9),-40,180),sv('<path d="M88 164H146V169H88V175L72 166.5L88 158Z"/>'),ab('IMMIGRATION · PARO AIRPORT',116.3,116.5,97,18,162,band=13,maxs=30,span=(28,152)),note='Garbled text in the centre removed and the airport line completed, matching the entry stamp.',spell='TION: PARO AIR AIRPO → IMMIGRATION · PARO AIRPORT',kind='redrawn',flag='I dropped the big "11" and the sideways "THIMPHU T H" that filled the date space. OK?',date=(116,118,24))
D(57,sw((82,54,325,84),'IMMIGRATION OFFICER',f="'DIN Alternate'"),note='Levelled; IMMIGRATTION corrected.',spell='IMMIGRATIION → IMMIGRATION')
D(61,ab("Philip S.W. Goldson Int'l Airport",124.7,124.6,103,-12,192,band=15,maxs=30,f="'Arial Narrow'"),note="Doubled Int'l removed and Philip corrected.",spell="Phllip → Philip; Int'l Int'l → Int'l")
D(62,sw((15,210,262,234),'BELIZE WESTERN BORDER STATION',f="'Arial Narrow'"),note='WESTERM corrected.',spell='WESTERM → WESTERN')
D(63,lift(80,98,260,150),note='Baked date removed.',baked='01 AL 2017',date=(163,126,33))
D(64,er(52,7.5,300,68),ln(4,5,356,5),tx((68,21,290,40),'BEACH NGOBILA'),note='Two outline figures that covered the lettering removed; name corrected to match the exit stamp.',spell='BEACH NACIONAL → BEACH NGOBILA',kind='redrawn')
D(65,er(10,9,313,35),tx((20,15,286,30),'REP. DEM. DU CONGO'),sv(E(303,23,11,11,2.2)),tx((299,17,307,29),'E',w=500),note='Country line corrected and moved clear of the badge.',spell='DREP. DEM. DU CONGC → REP. DEM. DU CONGO',kind='redrawn')
D(66,lift(112,62,210,98),date=(181,112),note='Cleaned.',flag='I dropped the italic word "Visas" inside the date brackets; the exit stamp has none. OK?')
D(67,er(250,58,274,124),sv(S_('<path d="M260 61H266.5V120H258"/>',2)),note='Ink smudge on the right bracket replaced with a clean bracket.')
