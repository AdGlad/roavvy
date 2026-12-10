from lib import *
b=E(450,290,440,280,10)+E(450,290,340,196,8)+P(arc(450,290,362,212,196,344),'REPUBLIQUE DU BURUNDI',54,fit=640)+P(arc(450,290,414,256,162,18,0),'COMMISSARIAT GENERAL DES MIGRATIONS',45,fit=880)+star(62,262,20)+star(838,262,20)
b+=T('ENTREE/9 F',450,184,50)+T('KANYARU-H',450,426,54)
add('burundi-bi-entry',900,580,b,(450,300,94),'genuine','bi_0')
b=R(8,8,884,464,0,8)+T('COMMISSARIAT SPECIAL',450,84,62,fit=780)+T('De Police de Pamelap',450,146,52,400,fit=640)+T('Immigration - Emigration',450,204,52,400,fit=700)
b+=T("Vu à l'entrée Le",50,386,46,400,a='start')+L(410,384,850,384,5,'0 12')+T('Le Commissaire de Police',450,444,50,fit=640)
add('guinea-gn-entry',900,480,b,(450,286,88),'genuine','gn_0')
