#!/usr/bin/env python3
"""Mide los fotogramas reales de TODAS las apps y paneles en una sesión sway sin GPU (el peor caso).

    tools/bench/apps60.py <carpeta con bc-shell> <salida.json> [panel,texto,files,files:img,settings,store,…]

Cada fila: fotogramas, fps, hueco mayor, fotogramas perdidos, coste (percentil 95), espera hasta el primero y «atasco»
(tiempo que el hilo principal estuvo parado: lo que de verdad se nota; los huecos al escribir son la espera entre teclas).

    CORES=0,1            núcleos que se usan
    LENTO=1000           equipo lento: µs de CPU cada 2 ms entre todo (2000 = un núcleo; 1000 = medio). Necesita root (cgroup v1)
    RZ=1                 solo cambiar el tamaño de las ventanas
    MODO='2560x1600 scale 2'   pantalla (Retina, 150 %…)
    NITIDEZ=1            en vez de medir, lista cada imagen con menos píxeles de los que ocupa en pantalla (borrosa)

Necesita sway, swaybg, grim y ffmpeg, y layer-shell-qt (LSQ=<carpeta de sus bibliotecas> si no está instalado)."""
import os,sys,subprocess,tempfile,time,csv,json,shutil,glob
REPO=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
B=os.path.abspath(sys.argv[1]); OUT=sys.argv[2]; SOLO=sys.argv[3].split(',') if len(sys.argv)>3 and sys.argv[3] else None
CORES=os.environ.get('CORES','0,1'); BK=os.environ.get('BK','software')
R=tempfile.mkdtemp(); os.chmod(R,0o700); H=R+'/h'
for d in ('.config/BC-OS','.config/bc','.cache/bc','.local/share/bc','Documentos','Descargas','Imágenes','Música','Escritorio','Proyectos'): os.makedirs(f'{H}/{d}')
for i in range(400): open(f'{H}/Documentos/Informe {i:03d}.txt','w').write('x\n'*(i+1))
for i in range(60): shutil.copy(REPO+'/docs/escritorio/capturas/52-novedades.jpg',f'{H}/Imágenes/Foto {i:02d}.jpg')
open(H+'/Documentos/largo.txt','w').write('\n'.join(f'Línea {i} de un texto largo para desplazar.' for i in range(3000)))
open(H+'/.config/BC-OS/bc-shell.conf','w').write('[General]\naspecto=dark\nbienvenida=true\nnovedadesVistas=0.9.33-beta\nfondo=/usr/share/bc/wallpapers/liquid-abismo.jpg\n')
D=H+'/.local/share/bc/'; os.makedirs(D+'notas')
for i in range(120): open(f'{D}notas/n{i:03d}.txt','w').write(f'Nota {i}\n'+'Texto de la nota, con varias líneas para desplazar.\n'*80)
json.dump([dict(id=f'r{i}',text=f'Recordatorio número {i}',title=f'Recordatorio número {i}',done=False) for i in range(90)],open(D+'recordatorios.json','w'))
json.dump([dict(id=f'e{i}',date=time.strftime('%Y-%m-%d',time.localtime(time.time()+86400*((i*7)%90-45))),days=1,title=f'Evento {i}',time=f'{8+i%11:02d}:00' if i%4 else '',dur=60,color=i%5,cal='casa') for i in range(200)],open(D+'calendario.json','w'))
MU='/tmp/fl-musica'
if not os.path.isdir(MU):
    os.makedirs(MU,exist_ok=True)
    for i in range(90): subprocess.run(['ffmpeg','-v','error','-f','lavfi','-i','anullsrc=r=8000:cl=mono','-t','1','-metadata',f'title=Canción {i}','-metadata',f'artist=Artista {i//10}','-metadata',f'album=Disco {i//3}',f'{MU}/c{i:02d}.flac'])
for f in os.listdir(MU): shutil.copy(MU+'/'+f,H+'/Música')
Q=os.environ.get('LSQ','')
env=dict(os.environ,HOME=H,XDG_CONFIG_HOME=H+'/.config',XDG_CACHE_HOME=H+'/.cache',XDG_DATA_HOME=H+'/.local/share',XDG_RUNTIME_DIR=R,WLR_BACKENDS='headless',WLR_RENDERER='pixman',WLR_LIBINPUT_NO_DEVICES='1',QT_QPA_PLATFORM='wayland',LANG='es_ES.UTF-8',BC_COMPOSITOR='sway',**({'QT_PLUGIN_PATH':Q+'/plugins','LD_LIBRARY_PATH':Q} if Q else {}),LIBGL_ALWAYS_SOFTWARE='1',BC_RENDER_BACKEND=BK,BC_RENDER_FORCE='1' if BK!='software' else '0',BC_RENDER_DISABLE_CORE='1',BC_RENDER_TIER='eficiente',PATH=B+':/home/user/BC-OS/build/overlay/usr/bin:'+os.environ['PATH'])
for k in ('DISPLAY','WAYLAND_DISPLAY'): env.pop(k,None)
open(R+'/c','w').write('output HEADLESS-1 mode --custom '+os.environ.get('MODO','1920x1080')+'\ndefault_border none\nfor_window [app_id="bc-.*"] floating enable, move position 400 120\nexec sh -c "env > %s/env; swaybg -i %REPO%/assets/wallpapers/liquid-abismo.jpg -m fill"\n'.replace('%REPO%',REPO)%R)
PRE=[]
if os.environ.get('LENTO'):   # máquina de la mitad: el total del grupo es LENTO µs de CPU cada 2 ms
    G='/sys/fs/cgroup/cpu/fl'+CORES.replace(',',''); os.makedirs(G,exist_ok=True)
    open(G+'/cpu.cfs_period_us','w').write('2000'); open(G+'/cpu.cfs_quota_us','w').write(os.environ['LENTO'])
    PRE=['sh','-c',f'echo $$ > {G}/cgroup.procs; exec "$@"','x']
sw=subprocess.Popen(PRE+['taskset','-c',CORES,'dbus-run-session','sway','-c',R+'/c'],env=env,stdout=open(R+'/sway.log','w'),stderr=subprocess.STDOUT)
for _ in range(60):
    time.sleep(.1)
    if os.path.exists(R+'/env') and os.path.getsize(R+'/env')>100: break
time.sleep(.3); E=dict(l.rstrip('\n').split('=',1) for l in open(R+'/env') if '=' in l)
# La vista desplazable más grande y visible de la ventana
F='(function(){var b=null,a=0;function v(o){if(!o||o.visible===false)return;if(o.contentY!==undefined&&o.flick&&o.contentHeight>o.height+40&&o.width*o.height>a){a=o.width*o.height;b=o}var c=o.children;if(c)for(var i=0;i<c.length;++i)v(c[i])}v(%s.contentItem);return b})()'
def scroll(root='win'):
    f=F%root
    return [(f'var f={f}; if(!f) throw "sin vista"; f.flick(0,-3500)','desplazar'),(f'var f={f}; f.flick(0,3500)','desplazar ↑')]
def guion(sc,ini=2200,paso=1100):
    t=ini; L=[]
    for js,n in sc: L.append(f'{t} /*{n}*/ {js}'); t+=paso
    L.append(f'{t} fin'); return '\n'.join(L)+'\n'
import socket,struct,threading
def ipc(cmd):
    k=socket.socket(socket.AF_UNIX); k.connect(E['SWAYSOCK']); b=cmd.encode(); k.sendall(b'i3-ipc'+struct.pack('<II',len(b),0)+b); h=k.recv(14); k.recv(65536); k.close()
def app(name,sc,arg=None,extra=None,paso=1100,mouse=None,talla=None):
    g=f'{R}/{name}.g'; o=f'{R}/{name}.csv'; open(g,'w').write(guion(sc,paso=paso))
    c=PRE+['taskset','-c',CORES,B+'/bc-shell']+(['--app',name.split(':')[0]] if name!='panel' else ['--no-splash'])+(['--open',arg] if arg else [])
    extra=dict(extra or {})
    if mouse: open(g+'.m','w').write(mouse); extra['BC_PERF_MOUSE']=g+'.m'
    e=dict(E,BC_PERF=g,BC_PERF_OUT=o,**({'QT_WAYLAND_SHELL_INTEGRATION':'layer-shell'} if name=='panel' else {}),**(extra or {}))
    lg=open(f'{R}/{name}.log','w'); p=subprocess.Popen(c,env=e,stdout=lg,stderr=subprocess.STDOUT)
    if talla:   # cambiar el tamaño como al arrastrar el borde: un tamaño cada 16 ms durante 0,8 s, en la escena «redimensionar»
        k=next(i for i,x in enumerate(sc) if x[1]=='redimensionar')
        def rz():
            while not (os.path.exists(o) and os.path.getsize(o)>0): time.sleep(.01)
            while 'redimensionar*/' not in open(o).read(): time.sleep(.02)
            for i in range(50): ipc(f'[app_id="bc-{name.split(":")[0]}"] resize set {900+i*8} {600+i*4}'); time.sleep(.016)
        threading.Thread(target=rz,daemon=True).start()
    try: p.wait(60)
    except subprocess.TimeoutExpired: p.kill()
    er=[l for l in open(f'{R}/{name}.log') if 'BC_PERF' in l or 'Error' in l]
    if er: print(name,'!',er[0].strip()[:200])
    return resumen(o)
def resumen(o):
    rows=list(csv.reader(open(o)))[1:]; M=[(float(r[0]),r[2].split('*/')[0][2:]) for r in rows if r[1]=='#']; fr=[(float(r[0]),r[1],int(r[2])) for r in rows if r[1] not in '#!']; blo=[(float(r[0]),int(r[2])/1000) for r in rows if r[1]=='!']; out=[]
    for i,(t,n) in enumerate(M):
        end=M[i+1][0] if i+1<len(M) else t+1100
        # Fotogramas en pantalla: instantes con algún dibujo (varias superficies en <4 ms cuentan como uno)
        w=[f for f in fr if t<=f[0]<end-20]; at=[d for x,d in blo if t-2<=x<end-20]; at=[round(max(at or [0])),len([d for d in at if d>16.7])]
        if len(w)<3: out.append((n,len(w),0,0,0,0,'',0,*at)); continue
        ts=sorted(f[0] for f in w); 
        sup={}
        for f in w: sup.setdefault(f[1],[]).append(f)
        k,v=max(sup.items(),key=lambda x:(len(x[1]),sum(f[2] for f in x[1])))   # la superficie que se anima
        a=sorted(f[0] for f in v); gaps=[y-x for x,y in zip(a,a[1:])]; vivos=[g for g in gaps if g<150]
        cost=sorted(f[2] for f in v); p95=cost[int(.95*(len(cost)-1))]/1000
        perd=sum(max(0,round(g/16.67)-1) for g in vivos); fps=1000*len(vivos)/sum(vivos) if vivos else 0
        out.append((n,len(a),round(fps,1),round(max(vivos or [0])),perd,round(p95,1),k,round(a[0]-t),*at))
    return out
esc={}
def W(js,n): return (js,n)
P=[(j,n) for n,j in (('calentar','1'),('Spotlight abre','UiState.spotlightOpen=true'),('Spotlight cierra','UiState.closePopups()'),('Centro de control abre','UiState.centerOpen=true'),('Centro de control cierra','UiState.closePopups()'),('Notificaciones abre','UiState.notifCenterOpen=true'),('Notificaciones cierra','UiState.closePopups()'),('Aplicaciones abre','UiState.launcherOpen=true'),('Aplicaciones cierra','UiState.closePopups()'),('Mission Control abre','UiState.toggleMission()'),('Mission Control cierra','UiState.toggleMission()'),('Aviso','Notifications.push("BC OS","Aviso de prueba","Entra y sale","",900)'),('Apagar abre','UiState.powerOpen=true'),('Apagar cierra','UiState.closePopups(); UiState.powerOpen=false'))]
esc['panel']=lambda: app('panel',P)
S=scroll(); C=[('1','calentar')]; Z=[('1','redimensionar')]
def A(k,sc,arg=None,talla=True,**kw): esc[k]=lambda: app(k,C+sc+(Z if talla else []),arg,talla=talla,**kw)
A('files',S+[('win.view="list"','vista lista')]+S+[('win.view="columns"','vista columnas'),('win.view="gallery"','vista galería'),('win.view="icons"','vista iconos')],H+'/Documentos')
A('files:img',S,H+'/Imágenes',talla=False)
A('settings',[x for n in (6,7,8,10,13,1,17,0) for x in [(f'win.page={n}',f'ir a {n}')]]+[('win.page=6','ir a 6')]+S)
A('store',S+[('win.section="installed"','instaladas'),('win.section="discover"','descubrir')])
A('notes',S)
A('music',S+[('win.section="songs"','canciones')]+S+[('win.section="albums"','álbumes')])
A('calendar',S+[('win.view="semana"','semana'),('win.view="dia"','día'),('win.view="ano"','año'),('win.view="mes"','mes')])
A('monitor',S+[('win.tab="memory"','memoria')])
A('preview',S,H+'/Documentos/largo.txt')
A('reminders',S)
A('clock',[('win.tab="cronometro"','cronómetro'),('win.tab="temporizador"','temporizador'),('win.tab="mundial"','mundial')])
A('calculator',[],talla=False)
# Dock (ampliación con el puntero), menús de la barra y Spotlight escribiendo
MP='\n'.join(['3300 move 600 1055 10','3350 move 1300 1050 900','4400 move 960 500 200','5500 move 95 14 10','5550 click','6600 move 260 14 700','7700 key Escape'])
esc['dock']=lambda: app('panel',[('1','calentar'),('1','Dock: ampliación'),('1','Dock: salir'),('1','menú abre'),('1','menús: recorrer'),('1','menú cierra')],mouse=MP)
esc['texto']=lambda: app('panel',[('UiState.spotlightOpen=true','Spotlight abre'),('1','Spotlight: escribir'),('1','Spotlight: borrar')],mouse='\n'.join(['3350 type ajustes']+[f'{4450+i*60} key Backspace' for i in range(7)]))
if os.environ.get('NITIDEZ'):
    esc.clear()
    J='(function(){var r={};var D=Screen.devicePixelRatio;var W=%s;function v(o,k){if(!o||o.visible===false||o.opacity===0)return;k=k*(o.scale||1);if(o.paintedWidth!==undefined&&o.fillMode!==undefined&&o.status===1&&o.paintedWidth>0&&o.border===undefined){var s=String(o.source);var m=(s.indexOf("image://")===0||/\\.svgz?$/.test(s))?D:1;var w=o.fillMode===2?Math.max(o.width,0):o.paintedWidth;var f=Math.max(o.implicitWidth*m/(w*D*k),o.implicitHeight*m/((o.fillMode===2?o.height:o.paintedHeight)*D*k));if(o.fillMode!==2)f=o.implicitWidth*m/(w*D*k);if(f<0.96){var key=f.toFixed(2)+" "+Math.round(o.implicitWidth*m)+"px en "+Math.round(w*D*k)+" "+s.replace("image://","").slice(0,22)+" "+s.slice(-26);r[key]=(r[key]||0)+1}}var c=o.children;if(c)for(var i=0;i<c.length;++i)v(c[i],k)}for(var q=0;q<W.length;++q)v(W[q].contentItem,1);var a=Object.keys(r).map(function(x){return [x,r[x]]});console.warn("AUD "+NOM+" "+JSON.stringify(a))})()'
    def au(n,w='[win]'): return (J.replace('%s',w).replace('NOM','"'+n+'"'),'aud '+n)
    def A(k,sc,arg=None,**kw):
        L=[('1','calentar')]
        for js,n in sc: L+=[(js,n),au(k+' '+n)]
        esc[k]=lambda: app(k,L,arg,paso=700,**kw)
    A('files',[('1','iconos'),('win.view="list"','lista'),('win.view="columns"','columnas'),('win.view="gallery"','galeria')],H+'/Documentos')
    A('files:img',[('1','iconos'),('win.view="gallery"; win.current=3','galeria')],H+'/Imágenes')
    A('settings',[(f'win.page={n}',f'p{n}') for n in (0,1,4,6,7,8,10,15,16,18,23)])
    A('store',[('1','descubrir'),('win.section="installed"','instaladas')])
    A('notes',[('1','x')]); A('reminders',[('1','x')]); A('monitor',[('1','x')])
    A('music',[('1','albumes'),('win.section="songs"','canciones')])
    A('calendar',[('1','mes')]); A('clock',[('1','x')])
    A('preview',[('1','x')],H+'/Imágenes'); A('calculator',[('1','x')])
    def PA(sc):
        L=[('1','calentar')]
        for js,n in sc: L+=[(js,n),au('panel '+n,'[{contentItem:root.contentItem},{contentItem:popLoader},{contentItem:dockLoader},{contentItem:bar},{contentItem:mission}]')]
        esc['panel']=lambda: app('panel',L,paso=900)
    PA([('1','escritorio'),('UiState.launcherOpen=true','aplicaciones'),('UiState.closePopups();UiState.centerOpen=true','centro'),('UiState.closePopups();UiState.notifCenterOpen=true','notif'),('UiState.closePopups();UiState.spotlightOpen=true','spotlight'),('UiState.closePopups();UiState.toggleMission()','mission')])
res={}
try:
    if os.environ.get('RZ'):   # solo cambiar de tamaño
        for k in list(esc): esc[k]=(lambda k=k: app(k,C+Z,None,talla=True)) if k not in ('panel','dock','texto','files:img','calculator') else None
        esc={k:v for k,v in esc.items() if v}
    for k,f in esc.items():
        if SOLO and k not in SOLO: continue
        res[k]=f()
        for r in res[k]: print(f'{k:10s} {r[0]:26s} {r[1]:4d} fot {r[2]:6.1f} fps  peor {r[3]:4.0f} ms  perdidos {r[4]:3d}  p95 {r[5]:5.1f} ms  +{r[7]:3d} ms  atasco {r[8]:4d} ms ×{r[9]}  {r[6]}',flush=True)
finally:
    sw.terminate(); json.dump(res,open(OUT,'w'),ensure_ascii=False)
    if os.environ.get('NITIDEZ'):
        for f in sorted(glob.glob(R+'/*.log')):
            for l in open(f,errors='replace'):
                if 'AUD ' in l: print(l[l.index('AUD ')+4:].strip())
    print(R)
