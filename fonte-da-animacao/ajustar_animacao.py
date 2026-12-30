"""Gera a versao Cavalo VI de horseride@ride.zcd a partir do arquivo do Ofhorse 1.0.0 (c) keiranross, GPL-3.0.
Mexe so nos valores das trilhas (dedos, punhos, bracos e tronco no galope); a estrutura do arquivo fica igual.
Uso: python3 -I ajustar_animacao.py entrada.zcd saida.zcd caminho-do-luau"""
import struct, sys, math, os, subprocess, tempfile
V=0x50000000
def joaat(s):
    h=0
    for c in s.lower().encode(): h=(h+c)&0xffffffff;h=(h+(h<<10))&0xffffffff;h^=h>>6
    h=(h+(h<<3))&0xffffffff;h^=h>>11;return (h+(h<<15))&0xffffffff
def mul(a,b):
    x,y,z,w=a;X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z)
def conj(q): return (-q[0],-q[1],-q[2],q[3])
def norm(q):
    n=math.sqrt(sum(a*a for a in q)); s=-1 if q[3]<0 else 1; return tuple(a*s/n for a in q)
def rot(q,v): return mul(mul(q,(*v,0)),conj(q))[:3]
def rz(g): a=math.radians(g)/2; return (0,0,math.sin(a),math.cos(a))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(v): n=math.sqrt(sum(a*a for a in v)); return tuple(a/n for a in v)
def frame(x,z):  # quaternion com eixos x e z (z ortogonalizado)
    x=unit(x); d=sum(a*b for a,b in zip(x,z)); z=unit(tuple(b-d*a for a,b in zip(x,z))); y=cross(z,x)
    m=[[x[i],y[i],z[i]] for i in range(3)]; t=m[0][0]+m[1][1]+m[2][2]
    if t>0:
        s=math.sqrt(t+1)*2; return norm(((m[2][1]-m[1][2])/s,(m[0][2]-m[2][0])/s,(m[1][0]-m[0][1])/s,s/4))
    i=max(range(3),key=lambda i:m[i][i]); j,k=(i+1)%3,(i+2)%3
    s=math.sqrt(1+m[i][i]-m[j][j]-m[k][k])*2; q=[0]*4; q[i]=s/4;q[j]=(m[j][i]+m[i][j])/s;q[k]=(m[k][i]+m[i][k])/s;q[3]=(m[k][j]-m[j][k])/s
    return norm(tuple(q))
def media(qs):
    r=qs[0]; s=[0]*4
    for q in qs:
        g=1 if sum(a*b for a,b in zip(q,r))>=0 else -1
        s=[a+g*b for a,b in zip(s,q)]
    return norm(tuple(s))
def nlerp(a,b,u):
    g=1 if sum(x*y for x,y in zip(a,b))>=0 else -1
    return norm(tuple(x*(1-u)+g*y*u for x,y in zip(a,b)))
def espelho(q): return (-q[0],-q[1],q[2],q[3])

class Arq:
    def __init__(s,p):
        s.d=bytearray(open(p,'rb').read()); s.b=16; s.clips={}
        for i in range(s.u32(0x50)):
            n=s.ptr(s.ptr(0x48)+8*i)
            while n is not None:
                c=s.ptr(n+8); a=s.ptr(s.ptr(s.ptr(c+0x68))); o=s.ptr(c+0x28)+16
                nome=bytes(s.d[o:s.d.index(0,o)]).decode().split('/')[-1].split('.')[0]
                s.clips[nome]=s.anim(a); n=s.ptr(n+16)
    def u16(s,o): return struct.unpack_from('<H',s.d,s.b+o)[0]
    def u32(s,o): return struct.unpack_from('<I',s.d,s.b+o)[0]
    def ptr(s,o):
        v=struct.unpack_from('<Q',s.d,s.b+o)[0]; return None if v==0 else v-V
    def anim(s,a):
        ossos=[s.u32(s.ptr(a+0x60)+12*k) for k in range(s.u16(a+0x68))]
        T={b:{'st':[], 'mv':[]} for b in ossos}; ini=0; total=s.u16(a+0x24)
        for bi in range(s.u16(a+0x58)):
            o=s.ptr(s.ptr(a+0x50)+8*bi)+0x20+16; h=o-0x20
            fo,=struct.unpack_from('<I',s.d,h+12); fr,=struct.unpack_from('<H',s.d,h+0x16); fl,=struct.unpack_from('<H',s.d,h+0x18)
            pos=o+fo+fr*fl; cnt=struct.unpack_from('<11H',s.d,pos); pos+=22; cur=o; bit=0
            for k,c in enumerate(cnt):
                it=struct.unpack_from('<%dH'%c,s.d,pos); pos+=2*(c+(-c%4))
                for x in it:
                    t=T[ossos[x>>2]]
                    if k==0: t['st'].append(cur); cur+=12
                    elif k==4:
                        nb,=struct.unpack_from('<I',s.d,cur); t['mv'].append((x&3,cur,nb,bit,o+fo,fl,fr,ini)); cur+=12; bit+=nb
                    elif k==2: t['mv'].append((x&3,cur,0,0,0,0,fr,ini)); cur+=4
                    elif k!=7: raise SystemExit(f'canal inesperado {k}')
            ini+=fr-1
        return {'T':T,'n':total}
    def ler(s,clip,osso):
        A=s.clips[clip]; t=A['T'][joaat('SKEL_'+osso)]
        def w(v): return (*v,math.sqrt(max(0,1-sum(a*a for a in v))))
        if t['st']: return [w(struct.unpack_from('<3f',s.d,t['st'][0]))]*A['n']
        r=[[0,0,0] for _ in range(A['n'])]
        for comp,cur,nb,bit,base,fl,fr,ini in t['mv']:
            if nb==0:
                for f in range(fr): r[ini+f][comp],=struct.unpack_from('<f',s.d,cur)
                continue
            _,q,of=struct.unpack_from('<Iff',s.d,cur)
            for f in range(fr):
                p=base+f*fl; r[ini+f][comp]=((int.from_bytes(s.d[p:p+fl],'little')>>bit)&((1<<nb)-1))*q+of
        return [w(v) for v in r]
    def por(s,clip,osso,qs):
        A=s.clips[clip]; t=A['T'][joaat('SKEL_'+osso)]; qs=[norm(q) for q in qs]
        if t['st']:
            assert all(max(abs(a-b) for a,b in zip(q,qs[0]))<1e-6 for q in qs),osso
            for o in t['st']: struct.pack_into('<3f',s.d,o,*qs[0][:3])
            return
        for comp,cur,nb,bit,base,fl,fr,ini in t['mv']:
            v=[qs[ini+f][comp] for f in range(fr)]; lo,hi=min(v),max(v)
            if nb==0:
                if hi-lo>0.004: print('aviso: componente fixo',clip,osso,comp,round(hi-lo,4))
                struct.pack_into('<f',s.d,cur,sum(v)/len(v)); continue
            M=(1<<nb)-1; q=(hi-lo)/M if hi>lo else 0.0
            struct.pack_into('<Iff',s.d,cur,nb,q,lo)
            for f in range(fr):
                p=base+f*fl; x=int.from_bytes(s.d[p:p+fl],'little')&~(M<<bit)
                x|=(round((v[f]-lo)/q) if q else 0)<<bit; s.d[p:p+fl]=x.to_bytes(fl,'little')

TRONCO=['ROOT','Spine_Root']+['Spine%d'%i for i in range(7)]
def antebraco(A,c,l):
    r=[(0,0,0,1)]*A.clips[c]['n']
    for o in TRONCO+[l+'_Clavicle',l+'_UpperArm',l+'_Forearm']: r=[mul(a,b) for a,b in zip(r,A.ler(c,o))]
    return r
def macio(qs,forca):
    """Reduz o movimento em volta da media e alisa a volta (o clipe se repete: ultimo quadro = primeiro)."""
    m=media(qs); ciclo=qs[:-1]; n=len(ciclo); out=[]
    for i in range(n):
        v=media([ciclo[(i+k)%n] for k in (-2,-1,-1,0,0,0,1,1,2)]); out.append(nlerp(m,v,forca))
    return out+[out[0]]
PULSO=(-.10,.34,-.36) # pulso em relacao ao meio dos ombros, igual ao HorseHands
def lua(v): return '{'+','.join(repr(float(x)) for x in v)+'}'
def calcular_maos(A,luau):
    """Roda o HorseHands fora do jogo: devolve os giros de bracos e dedos para cada quadro."""
    aqui=os.path.dirname(os.path.abspath(__file__)); fonte=open(os.path.join(aqui,'../scripts/lib/cavalo_vi/HorseHands.luau')).read()
    d=['DADOS={dedos={']
    for f in range(5):
        for k in range(3 if f==0 else 1): d.append('Finger%d%d=%s,'%(f,k,lua(A.ler('ride_idle','L_Finger%d%d'%(f,k))[0])))
    d.append('},clipes={')
    for c in A.clips:
        n=A.clips[c]['n']; Q=[(0,0,0,1)]*n; d.append(c+'={')
        for o in TRONCO: Q=[mul(a,b) for a,b in zip(Q,A.ler(c,o))]
        lados={}
        for l,s in(('L',-1),('R',1)):
            C=[mul(a,b) for a,b in zip(Q,A.ler(c,l+'_Clavicle'))]
            lados[l]=(C,[(s*.04+.16*v[0],.16*v[1],.16*v[2]) for v in (rot(q,(1,0,0)) for q in C)])
        meio=[sum(lados[l][1][i][k] for l in 'LR' for i in range(n))/(2*n) for k in range(3)]
        for l,(C,O) in lados.items():
            d.append(l+'={')
            for q,o in zip(C,O):
                if l=='R': q=mul((q[0],-q[1],-q[2],q[3]),(0,1,0,0)); o=(-o[0],o[1],o[2])
                alvo=((-meio[0] if l=='R' else meio[0])+PULSO[0],meio[1]+PULSO[1],meio[2]+PULSO[2])
                d.append('{C=%s,ombro=%s,alvo=%s},'%(lua(q),lua(o),lua(alvo)))
            d.append('},')
        d.append('},')
    d.append('}}')
    with tempfile.TemporaryDirectory() as t:
        p=os.path.join(t,'m.luau'); open(p,'w').write('local Maos=(function()\n'+fonte.replace('--BASE--','')+'\nend)()\n'+''.join(d)+'\n'+open(os.path.join(aqui,'gerar_maos.luau')).read())
        r=subprocess.run([luau,p],capture_output=True,text=True)
    if r.returncode: sys.exit(r.stderr or r.stdout)
    dedos,bracos={},{}
    for x in r.stdout.splitlines():
        x=x.split('\t')
        if x[0]!='Q': print(*x); continue
        if x[1]=='dedo': dedos[x[2]]=tuple(map(float,x[3:]))
        else: bracos.setdefault((x[1],x[2]),{})[int(x[3])]=tuple(map(float,x[4:]))
    return dedos,bracos

PORTE=1.06 # escala do cavalo para a qual as pernas sao ajustadas (o clipe original e para 1,00)
COXA,CANELA,QUADRIL=.46,.45,.09 # medidas aproximadas do Jason, em metros
def pernas(A,c):
    """Abre e estica as pernas para o pe chegar ao estribo de um cavalo maior, sem mudar a direcao do pe."""
    P=[mul(a,b) for a,b in zip(A.ler(c,'ROOT'),A.ler(c,'Pelvis'))]
    for l,s in(('L',-1),('R',1)):
        T,K,F=[],[],[]
        for p,t,k,f in zip(P,A.ler(c,l+'_Thigh'),A.ler(c,l+'_Calf'),A.ler(c,l+'_Foot')):
            wt=mul(p,t); wk=mul(wt,k); wf=mul(wk,f); dt,dk=rot(wt,(1,0,0)),rot(wk,(1,0,0))
            pe=tuple(COXA*a+CANELA*b for a,b in zip(dt,dk)); alvo=tuple(v*PORTE for v in pe); alvo=(alvo[0]+s*QUADRIL*(PORTE-1),*alvo[1:])
            d=math.sqrt(sum(v*v for v in alvo)); u=unit(alvo); e=sum(a*b for a,b in zip(dt,u)); lado=unit(tuple(a-e*b for a,b in zip(dt,u)))
            ca=(COXA**2+d*d-CANELA**2)/(2*COXA*d); assert ca<1,'perna curta'
            # o joelho gira em volta da linha quadril-pe ate ficar tao aberto quanto o lombo mais largo pede
            jx=COXA*dt[0]*PORTE+s*QUADRIL*(PORTE-1); w=cross(u,lado); sa=math.sqrt(1-ca*ca)
            def joelho(g): return tuple(ca*a+sa*(math.cos(g)*b+math.sin(g)*c_) for a,b,c_ in zip(u,lado,w))
            nt=joelho(min((i/500 for i in range(-250,251)),key=lambda g:(abs(COXA*joelho(g)[0]-jx),abs(g)))); nk=unit(tuple(a-COXA*b for a,b in zip(alvo,nt)))
            def vira(a,b): x=cross(a,b); return norm((*x,1+sum(i*j for i,j in zip(a,b))))
            nwt,nwk=mul(vira(dt,nt),wt),mul(vira(dk,nk),wk)
            T.append(mul(conj(p),nwt)); K.append(mul(conj(nwt),nwk)); F.append(mul(conj(nwk),wf))
        for o,q in((l+'_Thigh',T),(l+'_Calf',K),(l+'_Foot',F)): A.por(c,o,q)

def gerar(ent,sai,luau):
    A=Arq(ent)
    for c in A.clips:
        if c=='ride_gallop':
            for o in ['Pelvis']+['Spine%d'%i for i in range(1,7)]+['Neck0','Neck1','Neck2','Head']+[l+x for l in 'LR' for x in('_Thigh','_Calf','_Foot','_Clavicle')]:
                A.por(c,o,macio(A.ler(c,o),0.6))
    for c in A.clips: pernas(A,c)
    dedos,bracos=calcular_maos(A,luau)
    for (c,o),q in bracos.items(): A.por(c,o,[q[i] for i in sorted(q)])
    for c in A.clips:
        for o,q in dedos.items():
            A.por(c,'L_'+o,[q]*A.clips[c]['n']); A.por(c,'R_'+o,[(-q[0],-q[1],q[2],q[3])]*A.clips[c]['n'])
    open(sai,'wb').write(A.d); return A
if __name__=='__main__': gerar(sys.argv[1],sys.argv[2],sys.argv[3])
