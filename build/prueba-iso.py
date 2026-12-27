#!/usr/bin/env python3
"""prueba-iso.py <iso | vdi.zip | vdi> <x86_64|aarch64> [--arranque] — lo que haría cualquiera con la ISO, en una máquina virtual y sin tocar nada.

  1. Arranca la ISO y espera a que el sistema pida usuario.
  2. Instala BC OS en un disco vacío (bc-install, el mismo que usa la ventana de instalación).
  3. Arranca desde ese disco, espera la pantalla de inicio de sesión y repasa el sistema: servicios, paquetes, iconos y dueños.
Con el disco virtual (VDI) no hay nada que instalar: lo arranca tal cual y hace el mismo repaso. No se escribe en él.

Lo que no pasa no se publica. La 1.0.0 llegó a construirse sin arrancar en ARM64 (el núcleo no leía la compresión de la ISO) y sin poder
instalarse en máquinas virtuales (se paraba al final): solo se veía haciéndolo. Con /dev/kvm tarda minutos; sin él, media hora.
Necesita qemu-system-{x86,arm}, qemu-utils y el firmware UEFI (ovmf o qemu-efi-aarch64).
BC_GUARDA=<carpeta> conserva el disco instalado."""
import json, os, platform, re, shutil, signal, socket, subprocess, sys, tempfile, time

iso, arch = os.path.realpath(sys.argv[1]), sys.argv[2]
solo = '--arranque' in sys.argv; vdi = iso.endswith(('.vdi', '.vdi.zip'))
T = tempfile.mkdtemp(prefix='bc-iso-', dir=os.environ.get('BC_TMP')); t0 = time.time(); vm = None
kvm = os.access('/dev/kvm', os.R_OK | os.W_OK) and platform.machine() == arch
LENTO = 1 if kvm else 6       # sin KVM todo tarda varias veces más
CLAVE = 'Prueba-1234'; NOMBRE = 'Ana Prueba'
dice = lambda *a: print(f'[{int(time.time() - t0) // 60:02d}:{int(time.time() - t0) % 60:02d}]', *a, flush=True)


def hay(*fs):
    for f in fs:
        if os.path.isfile(f): return f
    sys.exit('Falta el firmware UEFI: ' + ' '.join(fs))


def fin(r, *a):
    dice(*a)
    if r and vm: print('--- lo último de la consola ---\n' + '\n'.join(limpio(vm.b).split('\n')[-45:]))
    if vm: vm.apaga()
    if os.environ.get('BC_GUARDA') and os.path.exists(T + '/disco'):      # para seguir a mano con lo instalado
        for a, b in (('disco', 'd.qcow2'), ('vars.fd', 'vars.fd')): shutil.move(f'{T}/{a}', f"{os.environ['BC_GUARDA']}/{b}")
    shutil.rmtree(T, ignore_errors=True); sys.exit(r)


limpio = lambda b: re.sub(r'\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b[=>()][0-9A-Z]?', '', b.decode('utf8', 'replace').replace('\r', ''))


class VM:
    def __init__(s, cd):
        s.b = b''; p = f'{T}/serie'; os.path.exists(p) and os.remove(p)
        ac = ['-accel', 'kvm', '-cpu', 'host'] if kvm else ['-accel', 'tcg,thread=multi,tb-size=1024', '-cpu', 'max' if arch == 'x86_64' else 'cortex-a76']
        if arch == 'x86_64':
            c = hay('/usr/share/OVMF/OVMF_CODE_4M.fd', '/usr/share/edk2/x64/OVMF_CODE.4m.fd'); v = hay('/usr/share/OVMF/OVMF_VARS_4M.fd', '/usr/share/edk2/x64/OVMF_VARS.4m.fd')
            m = ['qemu-system-x86_64', '-machine', 'q35', '-vga', 'none', '-device', 'VGA']
        else:
            c = hay('/usr/share/AAVMF/AAVMF_CODE.no-secboot.fd', '/usr/share/AAVMF/AAVMF_CODE.fd'); v = hay('/usr/share/AAVMF/AAVMF_VARS.fd')
            m = ['qemu-system-aarch64', '-machine', 'virt', '-device', 'virtio-gpu-pci,romfile=']
        if not os.path.exists(T + '/vars.fd'): shutil.copy(v, T + '/vars.fd'); prepara_vdi() if vdi else subprocess.run(['qemu-img', 'create', '-q', '-f', 'qcow2', T + '/disco', '40G'], check=True)
        a = m + ac + ['-smp', str(min(4, os.cpu_count())), '-m', '4096', '-display', 'none', '-nic', 'none', '-no-reboot', '-serial', f'unix:{p},server=on,wait=off', '-monitor', 'none',
                      '-drive', f'if=pflash,format=raw,readonly=on,file={c}', '-drive', f'if=pflash,format=raw,file={T}/vars.fd', '-device', 'qemu-xhci',
                      '-drive', f'file={T}/disco,if=none,id=hd,cache=unsafe', '-device', 'virtio-blk-pci,drive=hd']
        if cd: a += ['-drive', f'file={iso},if=none,id=cd,format=raw,readonly=on', '-device', 'usb-storage,drive=cd,removable=on,bootindex=1']
        s.p = subprocess.Popen(a); s.k = socket.socket(socket.AF_UNIX); s.k.settimeout(1)
        for _ in range(100):
            try: s.k.connect(p); break
            except OSError: time.sleep(.1)

    def espera(s, pat, seg, que):
        n = len(s.b); e = time.time() + seg * LENTO; r = re.compile(pat)
        while time.time() < e:
            try: d = s.k.recv(65536)
            except TimeoutError: d = b''
            except OSError: d = None
            if d: s.b += d
            m = r.search(limpio(s.b[max(0, n - 200):]) if d else '')
            if m: return m
            if s.p.poll() is not None: fin(1, f'LA MÁQUINA SE HA CERRADO esperando {que}')
        fin(1, f'FALLA: {que} no llega en {seg * LENTO // 60} min')

    def di(s, t): s.k.sendall(t.encode() + b'\n')

    def orden(s, o, seg=60):         # (código, lo que escribe). Cada orden, con su número: si no, valía el final de la anterior
        s.k_ = getattr(s, 'k_', 0) + 1; f = f'FIN{s.k_}'; n = len(s.b); s.di(f"{o}; echo FI''N{s.k_} $?"); m = s.espera(f + r' (\d+)', seg, f'«{o[:60]}»')
        return int(m[1]), re.sub(r'^(# ?)+', '', limpio(s.b[n:]).split(f"FI''N{s.k_} $?", 1)[-1].rsplit(f + ' ', 1)[0].strip()).strip()

    def entra(s, u, w):
        s.di(u); s.espera(r'(?i)(password|contraseña): *$', 60, 'la contraseña'); time.sleep(1); s.di(w)
        s.espera(r'❯|[$#] $', 60, 'la consola'); time.sleep(1)      # fish tarda diez segundos en dejar escribir por el puerto serie
        # (partida, como FIN: su propio eco parecía la petición y la clave se perdía)
        s.di("exec sudo -S -p CLA''VE: bash --norc"); s.espera(r'CLAVE:$', 60, 'sudo'); time.sleep(1); s.di(w); time.sleep(2)
        s.di("stty -echo cols 500; bind 'set enable-bracketed-paste off'; PS1='# '; export LC_ALL=C.UTF-8"); time.sleep(1); s.orden('true')

    def apaga(s):
        if s.p.poll() is None: s.p.kill()
        s.p.wait()


def prepara_vdi():
    """Capa encima del VDI, que no se toca. Lo único que cambia en ella: el menú de arranque pide también una consola por el puerto serie"""
    d = iso
    if iso.endswith('.zip'): d = f'{T}/d.vdi'; subprocess.run(['bash', '-c', 'unzip -p "$0" "*.vdi" > "$1"', iso, d], check=True)
    q = lambda *a: subprocess.run(['qemu-img', *a], check=True)
    q('create', '-q', '-f', 'qcow2', '-b', d, '-F', 'vdi', T + '/disco')
    esp = 'json:' + json.dumps({'driver': 'raw', 'offset': 1 << 20, 'size': 512 << 20, 'file': {'driver': 'qcow2', 'file': {'driver': 'file', 'filename': T + '/disco'}}})
    q('convert', '-O', 'raw', esp, T + '/esp'); e = {**os.environ, 'MTOOLS_SKIP_CHECK': '1'}
    g = subprocess.run(['mtype', '-i', T + '/esp', '::/grub/grub.cfg'], capture_output=True, text=True, check=True, env=e).stdout
    tty = 'ttyS0' if arch == 'x86_64' else 'ttyAMA0'; open(T + '/g', 'w').write(re.sub(r'(?m)^(  linux .*)$', rf'\1 systemd.wants=serial-getty@{tty}.service', g))
    subprocess.run(['mcopy', '-o', '-i', T + '/esp', T + '/g', '::/grub/grub.cfg'], check=True, env=e)
    q('convert', '-n', '-f', 'raw', '--target-image-opts', T + '/esp', f'driver=raw,offset={1 << 20},size={512 << 20},file.driver=qcow2,file.file.driver=file,file.file.filename={T}/disco')


signal.signal(signal.SIGTERM, lambda *a: fin(1, 'cortada'))
dice(f"Arranca {'el disco virtual' if vdi else 'la ISO'} {arch}", '(KVM)' if kvm else '(sin KVM: despacio)')
vm = VM(not vdi); vm.espera(r'login: *$', 240, 'el arranque'); dice('Arranca')
if solo: fin(0, 'Bien')
vm.entra('bc', 'bcos')
if not vdi:
    vm.orden(f'printf %s {CLAVE} > /tmp/p')
    dice('Instala'); r, _ = vm.orden(f'bc-install --auto --disk /dev/vda --user ana --full-name "{NOMBRE}" --password-file /tmp/p --hostname prueba > /tmp/i.txt 2>&1', 900)
    if r: print(vm.orden('tail -n 40 /var/log/bc-install.log')[1]); fin(1, f'FALLA: la instalación acaba con el código {r}')
    t = vm.orden("pgrep -a 'bc-idle|swayidle'; pgrep -x bc-shell > /dev/null || echo sin escritorio")[1]
    if t: fin(1, 'FALLA: la sesión de prueba se bloquearía a mitad de instalar: ' + t)
    # (la consola por el puerto serie es solo para esta prueba)
    vm.orden('mount /dev/vda2 /mnt && systemctl --root=/mnt enable serial-getty@ttyS0 serial-getty@ttyAMA0; umount /mnt; sync'); vm.apaga(); dice('Instalado; arranca desde el disco')
    vm = VM(False); vm.espera(r'login: *$', 240, 'el arranque del sistema instalado'); vm.entra('ana', CLAVE); dice('El sistema instalado arranca')
vm.orden('timeout 900 systemctl is-system-running --wait', 170); mal = []
pruebas = [
        ('servicios sin fallos', 'systemctl --failed --no-legend --plain', lambda t: not t),
        ('pantalla de inicio de sesión', 'pgrep -u greeter -af bc-greeter\\|bc-shell | head -n 1', lambda t: t),
        ('teclado del inicio de sesión', "tr '\\0' '\\n' < /proc/$(pgrep -u greeter -x bc-greeter | tail -n 1)/environ | grep XKB_DEFAULT_LAYOUT", lambda t: t.strip() == 'XKB_DEFAULT_LAYOUT=es'),
        ('arranque animado', 'grep -A1 ^Theme=bcos /etc/plymouth/plymouthd.conf; grep -ow quiet /proc/cmdline', lambda t: t.split() == ['Theme=bcos', 'DeviceTimeout=30', 'quiet']),
        ('versión', '. /etc/os-release; echo $VERSION; cat /usr/share/bc/version', lambda t: len(set(t.split())) == 1),
        # (los únicos huecos permitidos: el firmware que se quita aposta)
        ('dependencias', "pacman -Dk 2>&1 | grep -v \"'linux-firmware-\\|No database\\|0 missing\"", lambda t: not t),
        ('dueños', 'find / -xdev \\( -nouser -o -nogroup \\) 2>/dev/null | head', lambda t: not t),
        ('iconos', 'for f in devices/scalable/drive-harddisk places/scalable/folder mimes/scalable/text-x-generic; do [ -s /usr/share/icons/MacOS-Like-Dark/$f.svg ] || echo falta $f; done', lambda t: not t),
        ('programas', 'for p in sway bc-shell bc-terminal bc-greeter ghostty firefox Hyprland yay bc-actualizar; do command -v $p >/dev/null || echo falta $p; done; [ -x /opt/bc-sway/bin/sway ] || echo falta bc-sway', lambda t: not t),
        ('sin restos de la sesión de prueba', 'ls /etc/polkit-1/rules.d/50-bcos-instalar.rules 2>/dev/null; grep bc-live /etc/greetd/config.toml' + ('' if vdi else '; getent passwd bc'), lambda t: not t)]
# El VDI es un disco de 64 GB que solo ocupa lo que se usa: en el primer arranque la raíz tiene que crecer hasta llenarlo
pruebas += [('usa todo el disco', 'df -m --output=size / | tail -n 1', lambda t: int(t) > 60000)] if vdi else [('nombre completo', 'getent passwd ana', lambda t: f':{NOMBRE}:' in t)]
for que, o, bien in pruebas:
    t = vm.orden(o, 120)[1]; ok = bien(t); dice('OK   ' if ok else 'FALLA', que, '' if ok else ': ' + t[:600]); mal += [] if ok else [que]
fin(1 if mal else 0, 'NO PASA: ' + ', '.join(mal) if mal else 'Bien: arranca' + ('' if vdi else ', se instala') + ' y el sistema funciona')
