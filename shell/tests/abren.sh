#!/bin/sh
# abren.sh <bc-shell> — cada app, cada página de Ajustes y cada superficie del panel se abren de verdad, sin un solo aviso de QML
# y sin una página que se quede en blanco (transparente). build-repo.sh la pasa también con el Qt de Arch antes de publicar.
# Se ejecuta desde una carpeta aparte: junto a la compilación, Qt 6.12 lee el módulo de esa carpeta y no el integrado.
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; ln "$1" "$T/bc-shell" 2>/dev/null || cp "$1" "$T/bc-shell"
export HOME="$T/h" XDG_RUNTIME_DIR="$T/r" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software BC_INSTALL_TEST=1 BC_POWER_DRYRUN=1 BC_SHOT_DELAY=400 T
mkdir -p "$HOME/Documentos" "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"; echo Hola >"$HOME/Documentos/Nota.txt"; cp "$(dirname "$0")/../../assets/wallpapers/liquid-abismo.jpg" "$HOME/Foto.jpg" 2>/dev/null
mkdir "$HOME/Fotos"; for i in 01 02 03 04 05 06 07 08 09 10 11 12; do ln "$HOME/Foto.jpg" "$HOME/Fotos/f$i.jpg"; done
mkdir -p "$T/lento" "$HOME/copiado"; printf '#!/bin/sh\nexec sleep 30\n' >"$T/lento/cp"; chmod +x "$T/lento/cp"
mkdir -p "$T/h-c/.local/share/bc"; { printf '['; for i in $(seq 40); do printf '{"id":"p%s","name":"Persona %s","emails":[{"k":"","v":"p%s@ejemplo.es"}]},' $i $i $i; done; echo '{}]'; } >"$T/h-c/.local/share/bc/contactos.json"
# nombre|estado de muestra|JavaScript|opciones
{ for a in files notes calendar reminders music clock store monitor calculator preview installer photos backup passwords camera mail contacts; do echo "$a||--app $a"; done
  for p in general sonido red energia usuarios about aspecto dock fondo notificaciones wifi bluetooth pantallas teclado fecha accesibilidad barra \
           actualizacion almacenamiento idioma inicio instantaneas rendimiento huella envio vpn cortafuegos impresoras copias cuentas uso actividad limites inactividad permitidas; do
      echo "ajustes-$p||--app settings --open $p"; done
  echo "vista-imagen||--app preview --open $HOME/Foto.jpg"; echo "vista-texto||--app preview --open $HOME/Documentos/Nota.txt"
  echo "vista-lateral||--app preview --open $HOME/Fotos/f12.jpg|const i=thumbs.currentItem,y=i?i.mapToItem(thumbs,0,0).y:-1;if(thumbs.currentIndex!==11||y<0||y+i.height>thumbs.height+1)console.log('BAILA las miniaturas no llegan a la foto abierta:',thumbs.currentIndex,thumbs.count,y,thumbs.contentY,thumbs.height)"
  # Guardar: sus menús (también con más formatos de los que caben), las etiquetas y pasar de pequeño a entero y al revés
  formatos="$(i=0; while [ $i -lt 24 ]; do printf '%s{"name":"Formato_%s","globs":["*.f%s"]}' "$([ $i = 0 ] || echo ,)" $i $i; i=$((i + 1)); done)"
  echo 'guardar-menus||--app chooser --open {"mode":"save","name":"Carta","current":20,"folder":"'"$HOME"'","filters":['"$formatos"']}|win.filterMenu=true;win.tags=["rojo"]'
  extras='"choices":[{"id":"a","label":"Con_contraseña","options":[],"value":"true"},{"id":"b","label":"Codificación","options":[{"id":"0","label":"UTF-8"},{"id":"1","label":"UTF-16"}],"value":"1"}]'
  echo 'guardar-opciones||--app chooser --open {"mode":"save","name":"Carta.txt","folder":"'"$HOME"'",'"$extras"'}|win.pick("a","false");win.asking={c:win.choices[1],x:134,y:150,w:300}'
  echo 'guardar-entero||--app chooser --open {"mode":"save","name":"Carta.txt","folder":"'"$HOME"'",'"$extras"'}|win.expand(!win.wantBig)'
  echo 'guardar-ubicacion||--app chooser --open {"mode":"save","name":"Carta.txt","folder":"'"$HOME"'"}|win.placeMenu=true'
  echo 'elegir||--app chooser --open {"mode":"open","folder":"'"$HOME"'"}'; echo 'guardar||--app chooser --open {"mode":"save","name":"Carta.txt","folder":"'"$HOME"'"}'
  for v in list columns gallery; do echo "archivos-$v||--app files --open $v:$HOME/Documentos"; done; echo "archivos-recientes||--app files --open recientes"
  # Buscar en todo Inicio algo que no hay (tiene que decirlo), y que abrir una carpeta deje de buscar
  echo "archivos-buscar||--app files --open recientes|win.sift('zzzz');Qt.createQmlObject('import QtQuick;import BCShell;Timer{interval:350;running:true;onTriggered:{if(!win.searchAll)console.log(\"BAILA en Recientes no se busca en todo Inicio\");win.searchAll=false;Files.reload();if(!win.recents)console.log(\"BAILA un cambio en la carpeta saca de Recientes\");win.go(function(){Files.open(\"/usr\")})}}',win);Qt.createQmlObject('import QtQuick;import BCShell;Timer{interval:520;running:true;onTriggered:if(win.searchAll||Files.filter!=\"\"||win.recents)console.log(\"BAILA abrir una carpeta no deja de buscar\")}',win)"
  for d in evento-nuevo calendario-editar; do echo "$d|$d|--app calendar"; done
  for d in recordatorio-nuevo lista-nueva; do echo "$d|$d|--app reminders"; done
  for d in reloj-cronometro reloj-temporizador; do echo "$d|$d|--app clock"; done
  for d in musica-canciones musica-disco musica-sonando; do echo "$d|$d|--app music"; done
  for d in ajustes-buscar ajustes-menu; do echo "$d|$d|--app settings"; done; echo "impresora-nueva|impresora-nueva|--app settings --open impresoras"
  for d in uso-codigo uso-limite; do echo "$d|$d|--app settings --open uso"; done; for d in cuenta-datos cuenta-uso; do echo "$d|$d|--app settings --open cuentas"; done
  for d in vista-rapida seleccion; do echo "$d|$d|--app files --open $HOME"; done
  # Lo que cada app carga solo al usarlo (hojas, fichas, editores, menús): se carga y se enseña
  L='for(const l of X){if(!l.item)console.log("BAILA no se carga",l.source)}'; l() { echo "$L" | sed "s/X/[$1]/"; }
  echo "archivos-hojas||--app files --open $HOME/Documentos|diskLoader.active=manyLoader.active=innerL.active=true;fx.goToFolder();printSheet.files(['$HOME/Documentos/Nota.txt']);$(l diskLoader,manyLoader,innerL,gotoLoader,printSheet)"
  echo "archivos-titulo||--app files --open $HOME/Documentos|if(win.title!=='Documentos')console.log('BAILA la ventana de Archivos no se llama como su carpeta:',win.title)"
  echo "ajustes-titulo||--app settings --open sonido|if(win.title!==win.pageName||win.title==='')console.log('BAILA la ventana de Ajustes no se llama como su página:',win.title)"
  echo "archivos-menu||--app files --open $HOME/Documentos|fx.showMenu(80,80,false);if(!menu.up)console.log('BAILA el menú de Archivos no se abre')"
  echo "correo-escribir||--app mail|write({to:[{n:'Ana',m:'ana@ejemplo.es'}],subject:'Hola'});if(composers.length!==1)console.log('BAILA no se puede escribir un correo')"
  echo "correo-sugerencias||--app mail|let bad='';for(let k=0;k<40;++k){const r=Mail.suggest('pers',[]);if(!r.length||!r.every(x=>x.m.endsWith('@ejemplo.es')))bad=JSON.stringify(r).slice(0,90)||'nada'}if(bad)console.log('BAILA los contactos no salen al escribir a quién va el correo: '+bad)"
  # Con el menú abierto llega un correo o se rehace la cuadrícula: la fila que lo abrió ya no está, y lo elegido se hace igual
  echo "correo-menu-sin-fila||--app mail|const it=Qt.createQmlObject('import QtQuick;Item{function go(w){w.rowMenu(w.contentItem,200,200,{unread:true})}}',win.contentItem);it.go(win);it.destroy();if(!menu.up)console.log('BAILA el menú del correo no se abre');Qt.callLater(()=>{menu.cb('nada');menu.close()})"
  echo "fotos-menu-sin-celda||--app photos|const it=Qt.createQmlObject('import QtQuick;Item{function go(w){w.cellMenu(w.contentItem,200,200)}}',win.contentItem);it.go(win);it.destroy();if(!menu.up)console.log('BAILA el menú de Fotos no se abre');Qt.callLater(()=>{menu.cb('nada');menu.close()})"
  echo "correo-info||--app mail|accs.show('x');if(!accs.open)console.log('BAILA la información de la cuenta no se abre')"
  # Una copia larga (un cp que no acaba): una sola tarjeta de progreso, que se puede parar y se va
  echo "archivos-copia||--app files|const see=()=>{let n=0;const f=(i)=>{if(i.plain!==undefined&&i.sub!==undefined&&i.opacity>0.5)++n;for(const c of Array.from(i.children))f(c)};f(win.contentItem);return n};Files.bring(['$HOME/Foto.jpg'],'$HOME/copiado',true);const t=Qt.createQmlObject('import QtQuick;Timer{interval:750}',win.contentItem);t.triggered.connect(()=>{if(see()!==1||!Files.working||!Files.workStoppable)console.log('BAILA el progreso de una copia',see(),Files.working);Files.stopWork()});t.start()"
  echo "submenu-que-se-cierra||--app reminders|ctx.at(win.contentItem,200,200,[{label:'Más',items:[{label:'Uno',cmd:'u'}]},{label:'Dos',cmd:'d'}],()=>{});let m=null;const f=(i)=>{if(i.openSub!==undefined)m=m||i;for(const c of Array.from(i.children))f(c)};f(ctx);if(!m)console.log('BAILA no hay menú');else{const shut=()=>{if(m.subItem)m.openSub=-1};m.subItemChanged.connect(shut);m.openSub=0;if(m.subItem)console.log('BAILA el submenú se queda abierto')}"
  # Una hoja que se cierra ya no oye el teclado: con un segundo Intro se repetía lo que acababa de hacer
  echo "hoja-dos-intros||--app store|pwDialog.open=true;pw.text='a';pw.input.forceActiveFocus();const had=pw.input.activeFocus;pwDialog.open=false;if(!had||pw.input.activeFocus)console.log('BAILA la hoja cerrada sigue con el teclado',had)"
  echo "aviso-dos-intros||--app calendar|let n=0;ask.ask('¿?','',[{k:'a',t:'Sí'}],()=>{++n});ask.pick('a');ask.pick('a');if(n!==1||ask.activeFocus)console.log('BAILA el aviso contesta',n,'veces')"
  echo "correo-cuenta||--app mail|accs.create();if(!accs.open)console.log('BAILA no se puede añadir una cuenta')"; echo "contactos-cuenta||--app contacts|adder.create();if(!adder.open)console.log('BAILA no se puede añadir una cuenta')"
  echo "calendario-suscribir||--app calendar|subL.start();if(!subL.open)console.log('BAILA no se puede suscribir')"
  echo "recordatorio-ficha||--app reminders|const r=win.rows.find(x=>x.id);info.edit(win.contentItem,r?r.id:'');if(!info.open)console.log('BAILA la ficha no se abre');Qt.createQmlObject('import BCShell;ColorWell{}',win.contentItem).openPicker()"
  echo "notas-imprimir||--app notes|printSheet.text('Nota','Hola');$(l printSheet)"
  echo "panel-vista-rapida||--panel|root.quickLook('',['$HOME/Foto.jpg'],0,Qt.rect(0,0,0,0),false);if(!quick.open||!UiState.quickOpen)console.log('BAILA la vista rápida no se abre')"
  for d in launcherOpen centerOpen; do echo "clasico-$d||--panel|UiState.$d=true"; done; echo "panel-win-inicio|win|--panel|UiState.startOpen=true"
  echo "panel||--panel"; for d in autorizar-huella autorizar-clave launchpad-editar launchpad-menu launchpad-carpeta launchpad-buscar center-edit inicio spotlight-q ayuda win uso-tapa uso-avisos; do echo "panel-$d|$d|--panel"; done; } >"$T/apps"
cat >"$T/panel" <<'J'
centro|UiState.centerOpen=true
centro-wifi|UiState.centerOpen=true;UiState.centerPanel="wifi"
centro-bluetooth|UiState.centerOpen=true;UiState.centerPanel="bluetooth"
centro-concentracion|UiState.centerOpen=true;UiState.centerPanel="focus"
notificaciones|UiState.notifCenterOpen=true
ciudad|UiState.notifCenterOpen=true;UiState.cityEdit=true
spotlight|UiState.spotlightOpen=true
boton-verde|root.greenOver=true;UiState.tilePop={id:Sway.focusedId,x:300,y:90,near:true};Qt.callLater(()=>{const r=popWin.inputRect;if(r.width<100||r.width>600)console.log("BAILA el menú del botón verde coge el puntero de toda la pantalla",r);const t=Qt.createQmlObject("import QtQuick; Timer{interval:600;running:true}",root);t.triggered.connect(()=>{if(UiState.tilePop===null)console.log("BAILA el menú del botón verde se va con el puntero aún en el botón");root.greenOver=false;const u=Qt.createQmlObject("import QtQuick; Timer{interval:600;running:true}",root);u.triggered.connect(()=>{if(UiState.tilePop!==null)console.log("BAILA el menú del botón verde no se va al apartar el puntero")})})})
spotlight-nada|UiState.spotlightOpen=true;spotlightRef.setText("qwxzqwxz");spotlightRef.refresh();const r=spotlightRef.results;if(!r.length||r[r.length-1].kind!=="web"||r[spotlightRef.selected].kind==="header")console.log("BAILA Spotlight sin resultados se queda mudo")
spotlight-prisa|const s=spotlightRef,T=(ms,f)=>{const t=Qt.createQmlObject("import QtQuick; Timer{interval:"+ms+";running:true}",root);t.triggered.connect(f)};UiState.spotlightOpen=true;s.setText("a");s.refresh();T(200,()=>{let n=0;const go=()=>{s.setText(["mon","cal","ar","no"][n%4]);s.refresh();T(60,()=>{s.reset();s.setText("a");s.refresh();if(++n<3)T(80,go)})};go()})
launchpad|UiState.launcherOpen=true
mission|UiState.missionOpen=true
mission-fondo|const t0=Date.now();UiState.missionOpen=true;mission.tChanged.connect(function(){if(mission.t>0&&!mission.primed&&Date.now()-t0<350)console.log("BAILA","Mission Control abre sin su fondo")})
mission-tarde|UiState.missionOpen=true;mission.begin();Quick.captured(mission.tag,"/tmp/no-vale.ppm",true);if(mission.shot!==""||!mission.late)console.log("BAILA Mission Control usa una captura en la que ya sale él");const o={};o[7]="/tmp/v.ppm";mission.own=o;const w={id:7,inX:0,inY:0,rectW:80,rectH:60,workspace:"otro",decoX:0,decoY:0};if(mission.photo(w).indexOf("/tmp/v.ppm")<0||mission.photo(Object.assign({},w,{id:8}))!=="")console.log("BAILA la miniatura de una ventana de otro escritorio")
notificaciones-tapadas|const c=Qt.createComponent("NotificationCenter.qml"),n=c.createObject(root.contentItem||null),w=(x,y)=>({minimized:false,rectW:100,decoX:x,decoY:y});if(!n)console.log("BAILA sin centro de notificaciones",c.errorString());else if(!n.under(w(UiState.sw-150,40))||n.under(w(0,40))||n.under(w(UiState.sw-150,400)))console.log("BAILA el título del centro de notificaciones no sabe si tiene una ventana debajo")
notificaciones-dock|UiState.notifCenterOpen=true;const l=Array.from(popLoader.item.children).map(c=>c.item?Array.from(c.item.children).find(x=>x.overDock!==undefined):null).find(x=>x);if(!l)console.log("BAILA sin centro de notificaciones");else{const over=(UiState.sw+dockGG.baseW)/2>UiState.sw-l.width-Theme.px(16);if(over!==l.overDock||l.maxH>popWin.height-(over?dockWin.exclusive:0))console.log("BAILA el centro de notificaciones cae encima del Dock",over,l.overDock,l.maxH,popWin.height)}
portapapeles|UiState.clipboardOpen=true
emojis|UiState.emojiOpen=true
asistente|UiState.assistantOpen=true
galeria|UiState.widgetGalleryOpen=true
menu|UiState.menu="system"
forzar|UiState.forceQuitOpen=true
apagar|UiState.openPower("poweroff")
pila|UiState.stackOpen=true
mosaico|UiState.tilePop={x:300,y:90}
contextual|UiState.openContextMenu([{label:"Abrir",cmd:""},{label:"Más",sub:[{label:"Uno",cmd:""}]}],Qt.point(400,300))
captura|UiState.screenshotOpen=true
selector|UiState.switcherOpen=true
bloqueo|UiState.locked=true
apagar-barra|UiState.powerAction="reboot";Qt.createQmlObject('import QtQuick;Timer{interval:700;running:true;onTriggered:if(UiState.barDim<1)console.log("BAILA el diálogo de apagar no oscurece la barra",UiState.barDim)}',root)
salir|const b=(...x)=>console.log("BAILA al salir:",...x),v={id:1,appId:"m"},d={id:2,dialog:true};if(root.leaveStep([],[],0)!=="go"||root.leaveStep([v],[],5)!==""||root.leaveStep([v,d],[],200)!=="wait"||root.leaveStep([v,d],[2],5)!==""||root.leaveStep([v],[],100)!=="stay")b("no espera a las apps como debe");let h="";Power.executed.connect(a=>{h=a;if(root.curtain<1)b("se hace antes de fundir a negro",root.curtain)});root.leave("logout");if(root.leaving!=="logout"||h!=="")b("no espera al fundido");Qt.createQmlObject('import QtQuick;Timer{interval:850;running:true;onTriggered:if(root.curtain<1)console.log("BAILA al salir, la pantalla no llega a negro",root.curtain)}',root)
bloqueo-sitio|UiState.locked=true;Qt.createQmlObject('import QtQuick;Timer{interval:60;repeat:true;running:true;property int n:0;onTriggered:{if(++n>100){stop();console.log("BAILA no llega a cubrir")}else if(root.covered&&n>5){stop();if(!dockWin.shown||!barWin.shown)console.log("BAILA al bloquear se quita la barra o el Dock: el sitio útil cambia y las ventanas se mueven");if(bar.visible||dockGG.visible)console.log("BAILA bajo el bloqueo se dibujan la barra o el Dock")}}}',root)
precarga|for(const n of root.later.concat(["Welcome","WhatsNew","Widgets","Taskbar","Dock","ControlCenter","LauncherPanel","StartMenu"])){const c=Qt.createComponent(n+".qml");if(c.status!==Component.Ready)console.log("BAILA no se carga",n,c.errorString())}
novedades|root.newsOpen=true
acerca|UiState.aboutApp="bc-files"
bienvenida|UiState.welcomeOpen=true
calidad|Render.setQuality("alto");Qt.createQmlObject('import QtQuick;import BCShell;Item{id:r;width:220;height:160;function im(){for(let n=0;n<g.children.length;++n){const c=g.children[n];if(String(c.source).startsWith("image://glass")&&c.visible)return c.width} return 0} Glass{id:g;anchors.fill:parent} Timer{interval:350;running:true;onTriggered:{const w=r.im();Render.setQuality("minimo");if(w<=220)console.log("ENCOGE: sin sombra que medir",w);else if(r.im()!==w)console.log("ENCOGE",w,r.im())}}}',contentItem)
altura|Qt.createQmlObject('import QtQuick;import BCShell;Item{id:r;width:200;height:90;function py(f){return Math.round(f.now.mapToItem(r,0,0).y+f.now.baselineOffset)} function px(f){return Math.round(f.now.mapToItem(r,0,0).x)} TextFade{id:a;width:200;height:40;text:"uno";align:Text.AlignLeft;font.pixelSize:12} TextFade{id:b;width:200;height:40;text:"dos";font.pixelSize:12} property int ya;property int yb;property int xb;Timer{interval:60;running:true;onTriggered:{r.ya=r.py(a);r.yb=r.py(b);r.xb=r.px(b);a.text="dos";b.text="sod"}} Timer{interval:450;running:true;onTriggered:if(Math.abs(a.baselineOffset-r.py(a))>1||r.py(a)!==r.ya||r.py(b)!==r.yb||Math.abs(r.px(b)-r.xb)>2||r.px(a)!==0)console.log("BAILA",r.ya,r.py(a),r.yb,r.py(b),r.xb,r.px(b),r.px(a))}}', root)
aviso-clic|let T;try{T=Qt.createQmlObject('import QtTest;TestEvent{}',root)}catch(e){};const b=(...x)=>console.log("BAILA pulsar un aviso:",...x),en=(ms,f)=>{const t=Qt.createQmlObject('import QtQuick;Timer{}',root);t.interval=ms;t.triggered.connect(f);t.start()};Notifications.push("Una app","Título","Texto","",9000);if(T)en(380,()=>{T.mouseClick(notifCard,120,40,1,0,-1);if(Notifications.visible||Notifications.history.length)b("no lo atiende");if(!UiState.notifCenterOpen)b("no lleva a ningún sitio")})
barra-app|UiState.frontApp="org.xfce.mousepad";UiState.spotlightOpen=true;root.settleFront();if(UiState.frontApp!=="org.xfce.mousepad")console.log("BAILA la barra cambia de app al abrir Spotlight");UiState.spotlightOpen=false;root.settleFront();if(UiState.frontApp!=="org.xfce.mousepad")console.log("BAILA la barra parpadea al cerrar Spotlight")
dock-terminal|const e=dockGG.entries([{appId:"bc-terminal"},{appId:"foot"},{appId:"mousepad"}]).map(x=>x.key);if(e.indexOf("app:mousepad")<0||e.some(k=>/foot|bc-terminal/.test(k))||!dockGG.isRunning("terminal",["bc-terminal"])||!dockGG.isRunning("terminal",["foot"]))console.log("BAILA el Dock y la Terminal:",e)
dock-menu|const b=(...x)=>console.log("BAILA el menú del Dock:",...x),L=(k,on,p)=>dockGG.appMenu({key:k,appId:"mousepad",name:"M",pinned:p},on).filter(i=>!i.sep).map(i=>i.label+(i.items?"["+i.items.map(j=>j.label)+"]":"")).join("|"),q="Opciones[Quitar del Dock,Mostrar en Archivos]|";if(L("app:mousepad",false,true)!==q+"Abrir")b(L("app:mousepad",false,true));if(L("app:mousepad",true,false)!==q.replace("Quitar del","Mantener en el")+"Mostrar todas las ventanas|Ocultar|Salir")b(L("app:mousepad",true,false));if(L("archivos",false,true)!=="Abrir"||L("lanzador",false,true)!=="Abrir")b("Archivos y Aplicaciones no se quitan");const c=Qt.createQmlObject("import QtQuick; Item{property real sz:0;width:40}",dockGG);c.height=dockGG.plateH;c.sz=dockGG.bs;dockGG.hoverX=90;const y=dockGG.menuPoint(c).y-(UiState.sh-dockGG.height)-c.mapToItem(null,0,0).y;if(y>dockGG.plateH-dockGG.padY-dockGG.maxIcon)b("tapa el icono ampliado",y);dockGG.hoverX=-1
barra-teclas|const pop=popLoader.item,menu=Array.from(pop.children).find(c=>c.glide===true),b=(q,...x)=>console.log("BAILA el teclado en la barra:",q,...x);UiState.frontApp="org.xfce.mousepad";UiState.openMenu("system",0);if(!root.menuKeys)b("un menú abierto no pide el teclado");bar.item.side(1);if(UiState.menu!=="app")b("→",UiState.menu);bar.item.side(-1);bar.item.side(-1);if(UiState.menu.indexOf("m")!==0)b("←",UiState.menu);bar.item.side(1);if(UiState.menu!=="system")b("→ al final",UiState.menu);menu.press({key:Qt.Key_Down,text:"",modifiers:0});if(menu.current<0)b("↓");const o=[];UiState.panelKeys=true;UiState.whenBack(()=>o.push(1));if(o.length)b("teclas antes de devolver el foco");UiState.panelKeys=false;if(o.length!==1)b("teclas perdidas");Qt.createQmlObject('import QtQuick;import BCShell;Item{id:r;signal ver();Timer{interval:200;running:true;onTriggered:r.ver()}}',root).ver.connect(()=>{if(!pop.focus)b("el foco no llega al menú")})
menu-ayuda|const pop=popLoader.item,b=(...x)=>console.log("BAILA buscar en Ayuda:",...x),ms=AppMenus.menusFor(UiState.frontApp);UiState.openMenu("m"+(ms.length-1),300);Qt.createQmlObject('import QtQuick;import BCShell;Item{id:r;signal ver(int n);Timer{property int n:0;interval:260;repeat:true;running:true;onTriggered:r.ver(++n)}}',root).ver.connect(n=>{const c=Array.from(pop.children).find(x=>x.glide===true);if(n===1){if(!c.helpSearch)b("no se abre");c.query="ventana"}else if(n===3){const f=(i,o)=>{if(i.text&&i.visible&&i.implicitWidth>0&&i.x>=0)o.push(i);for(const k of Array.from(i.children||[]))f(k,o);return o};if(!c.hits.length)b("no encuentra nada");for(const t of f(c,[])){const x=t.mapToItem(c,0,0).x;if(x+t.implicitWidth>c.width+1&&t.text.indexOf("▸")>=0)b("no cabe",t.text,Math.round(x+t.implicitWidth),Math.round(c.width))}}})
menu-vivo|const pop=popLoader.item,b=(q,...x)=>console.log("BAILA un menú que la app pone al día:",q,...x),I=n=>[{label:"A",cmd:"a"},{label:"Tipo",items:[{label:"Uno",cmd:"u"},{label:"Dos",top:7,items:n}]}];UiState.openContextMenu(I([]),Qt.point(300,200));Qt.createQmlObject('import QtQuick;import BCShell;Item{id:r;signal ver();Timer{interval:250;running:true;onTriggered:r.ver()}}',root).ver.connect(()=>{const c=Array.from(pop.children).find(x=>x.keep&&x.opened&&!x.glide);if(!c)return b("no se abre");c.pick(1);const s=c.subItem;if(!s)return b("sin submenú");s.pick(1);UiState.contextItems=I([{label:"X",cmd:"x"}]);if(c.openSub!==1||c.subItem!==s)b("cierra el submenú");else if(s.current!==1||s.openSub!==1)b("pierde la fila",s.current);else if(!s.subItem||s.subItem.items.length!==1)b("no rellena el de dentro");UiState.contextItems=[{label:"Otra",cmd:"o"}];if(c.current!==-1||c.openSub!==-1)b("guarda la fila de otro menú")})
panel-seguido|const b=(...x)=>console.log("BAILA de un menú a otro panel:",...x);let ido=0,hecho=0;const lz=Array.from(popLoader.item.children).find(c=>String(c.source).endsWith("PowerDialog.qml"));popWin.visibleChanged.connect(()=>{if(!popWin.visible)ido++});lz.loaded.connect(()=>hecho++);const paso=[()=>UiState.openMenu("system",0),()=>{UiState.closePopups();UiState.powerAction="reboot"},()=>UiState.closePopups(),()=>UiState.powerAction="logout",()=>{UiState.closePopups();UiState.openMenu("system",0)},()=>UiState.closePopups()];let i=0;Qt.createQmlObject('import QtQuick;import BCShell;Item{signal ver();Timer{interval:70;running:true;repeat:true;onTriggered:parent.ver()}}',root).ver.connect(()=>{if(i<paso.length)paso[i++]();else if(i++===paso.length){if(ido)b("la ventana se oculta y vuelve",ido,"veces");if(hecho!==1)b("el diálogo se crea",hecho,"veces")}})
iconos|Qt.createQmlObject('import QtQuick;import BCShell;Item{width:60;height:30;Icon{id:a;size:20;name:"list-add-symbolic"} Icon{id:b;x:30;size:20;name:"accessories-notes"} Timer{interval:250;running:true;onTriggered:{a.name="";b.name=""}} Timer{interval:400;running:true;onTriggered:{a.name="edit-find-symbolic";b.name="application-pdf"}}}', root)
J
# «spotlight-prisa»: borrar y volver a escribir mientras las filas se funden no deja llamadas a filas que ya no están
# «mission-tarde»: una captura de la pantalla que llega con Mission Control ya abierto no se usa: saldría él mismo
# «mission-fondo»: el gesto no empieza hasta tener las miniaturas y el fondo desenfocado
# «aviso-clic»: un clic de verdad (con el módulo QtTest, si está: en Arch siempre) llega al aviso y no se queda en el gesto de deslizar
# «barra-app»: con el teclado en el panel (Spotlight…), la barra sigue con la app de delante
# «barra-teclas»: un menú de la barra se queda con el teclado, ← → pasan a los de al lado, y lo que pulse en la app espera a que lo recupere
# «dock-menu»: lo que ofrece (como macOS) y que no tapa el icono ampliado
# «dock-terminal»: la de BC o una de respaldo, es la misma app: un icono y su punto
# «precarga»: lo que el panel deja para después se puede cargar
# «iconos»: uno que se queda sin nombre no pide un dibujo que no existe
# «altura»: un texto que cambia dentro de una caja más alta que él se queda a su altura
# «calidad»: al bajar la calidad sola, el vidrio que se ve no encoge antes de tener su imagen nueva
# Algo grande con contenido que sigue transparente cuando ya tendría que verse: una transición que se quedó a medias
BLANCO='(function f(i) { if (i.opacity < 0.02 && i.visible && i.width > 250 && i.height > 150 && i.children.length > 0) console.log("EN BLANCO", i, i.width, i.height, i.children.length); for (let n = 0; n < i.children.length; ++n) f(i.children[n]) })(contentItem)'; export BLANCO
MEDIO=$(cat "$(dirname "$0")/medio.js"); export MEDIO      # bordes y líneas en medio punto
MAL='EN BLANCO|MEDIO PUNTO|ENCOGE|BAILA|Failed to get image|qrc:/|is not a type|failed to load|ReferenceError|TypeError|Cannot (assign|override)|unavailable|loop detected|Unable to assign'; export MAL
# El inicio de sesión, junto al escritorio: si no arranca, nadie puede entrar
G="$(dirname "$1")/bc-greeter"; if [ -x "$G" ]; then
  ln "$G" "$T/bc-greeter" 2>/dev/null || cp "$G" "$T/bc-greeter"; G="$T/bc-greeter"
  timeout 40 "$G" --check --size 1280x800 --lang es_ES --screenshot "$T/login.png" >"$T/login.log" 2>&1; r=$?
  if [ $r != 0 ] || [ ! -s "$T/login.png" ] || grep -E "$MAL" "$T/login.log"; then echo "FALLA inicio de sesión ($r)"; head -8 "$T/login.log"; FALLO=1; fi
fi
{ while IFS='|' read -r n d o x; do printf '%s\0%s\0%s\0%s\0' "$n" "$d" "$x" "$o"; done <"$T/apps"; while IFS='|' read -r n j; do printf 'panel-%s\0\0%s\0--panel\0' "$n" "$j"; done <"$T/panel"; } |
xargs -0 -P4 -n4 sh -c 'n=$0; d=$1; j=$2; mkdir -p "$T/r-$n"; chmod 700 "$T/r-$n"; export XDG_RUNTIME_DIR="$T/r-$n"
  case "$n" in clasico-*) export BC_CLASSIC=1;; correo-sugerencias) export HOME="$T/h-c";; archivos-copia) export PATH="$T/lento:$PATH";; esac; [ -n "$d" ] && export BC_DEMO="$d"; case "$3" in --app*) j="$BLANCO;$MEDIO;$j"; export BC_SHOT_DELAY=1200;; *) j="$MEDIO;$j"; export BC_BURST_MS=230;; esac; [ -n "$j" ] && export BC_BURST=x:4 BC_BURST_MS=${BC_BURST_MS:-150} BC_BURST_JS="$j"
  timeout 40 "$T/bc-shell" $3 --lang es_ES --screenshot "$T/$n.png" >"$T/$n.log" 2>&1
  r=0; { [ -s "$T/$n.png" ] || [ -n "$(ls "$T/$n"* | grep -v log)" ]; } || r=1; grep -E "$MAL" "$T/$n.log" >"$T/$n.mal" && r=1
  [ $r = 0 ] && exit 0; echo "FALLA $n"; sort "$T/$n.mal" | uniq -c | head -8; exit 1'
r=$?; [ -z "${FALLO:-}" ] || r=1; exit $r
