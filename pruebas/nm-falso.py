"""NetworkManager de mentira para pruebas/wifi.sh, registrado en el bus que se le dé como «del sistema».
F_WIFI=ok|badpass|drop|rfkill|portal. La contraseña buena de «badpass» es correcta1.
Hay dos redes ocultas con contraseña correcta1: «Sotano» (WPA2) y «Sotano3» (solo WPA3), que no sale en la lista
hasta que alguien la busca por su nombre. Set de «Connectivity» sirve para que la prueba la cambie."""
import dbus, dbus.service, os
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True)
bus = dbus.SystemBus()
P='org.freedesktop.DBus.Properties'; OM='org.freedesktop.DBus.ObjectManager'
NM='org.freedesktop.NetworkManager'; R='/org/freedesktop/NetworkManager'
WIFI=os.environ.get('F_WIFI','ok')
B=dbus.Boolean; U=dbus.UInt32; O=dbus.ObjectPath; S=dbus.String
def ao(l): return dbus.Array([O(x) for x in l],signature='o')
def log(*a): print('nm',*a,flush=True)
class Obj(dbus.service.Object):
    def __init__(s,path,ifaces):
        s.path=path; s.ifaces=ifaces; super().__init__(bus,path)
    @dbus.service.method(P,'ss','v')
    def Get(s,i,n): return s.ifaces[i][n]
    @dbus.service.method(P,'s','a{sv}')
    def GetAll(s,i): return s.ifaces.get(i,{})
    @dbus.service.method(P,'ssv')
    def Set(s,i,n,v):
        log('set',n,v)
        if not (n=='WirelessEnabled' and WIFI=='rfkill'): s.cambia(i,**{str(n):v})
    @dbus.service.signal(P,'sa{sv}as')
    def PropertiesChanged(s,i,c,inv): pass
    def cambia(s,i,**kw):
        s.ifaces[i].update(kw); s.PropertiesChanged(i,kw,[])
class Manager(Obj):
    @dbus.service.method(NM,'','ao')
    def GetDevices(s): return ao([dev.path])
    @dbus.service.method(NM,'','ao')
    def GetAllDevices(s): return ao([dev.path])
    @dbus.service.method(NM,'','u')
    def CheckConnectivity(s): return U(4)
    @dbus.service.method(NM,'a{sa{sv}}oo','oo')
    def AddAndActivateConnection(s,con,d,ap):
        psk=str(con.get('802-11-wireless-security',{}).get('psk',''))
        log('add',dict((k,dict(v)) for k,v in con.items()).get('802-11-wireless-security'),ap)
        if psk and len(psk)<8:
            raise dbus.DBusException('802-11-wireless-security.psk: property is invalid',name=NM+'.Settings.Connection.InvalidProperty')
        c=nueva(con,ap)
        if str(ap)=='/': log('oculta',bytes(c.data['802-11-wireless']['ssid']).decode(),bool(c.data['802-11-wireless'].get('hidden')))
        a=activa(c,ap,psk); return O(c.path),O(a.path)
    @dbus.service.method(NM,'ooo','o')
    def ActivateConnection(s,c,d,ap):
        log('activate',c,ap); c=cons[str(c)]; return O(activa(c,ap,str(c.secrets)).path)
    @dbus.service.method(NM,'o')
    def DeactivateConnection(s,a): log('deactivate',a); baja(2,39)
    @dbus.service.signal(NM,'o')
    def DeviceAdded(s,p): pass
    @dbus.service.signal(NM,'u')
    def StateChanged(s,p): pass
class Settings(Obj):
    I=NM+'.Settings'
    @dbus.service.method(I,'','ao')
    def ListConnections(s): return ao(cons)
    @dbus.service.signal(I,'o')
    def NewConnection(s,p): pass
    @dbus.service.signal(I,'o')
    def ConnectionRemoved(s,p): pass
class Con(Obj):
    I=NM+'.Settings.Connection'
    @dbus.service.method(I,'','a{sa{sv}}')
    def GetSettings(s): return s.data
    @dbus.service.method(I,'s','a{sa{sv}}')
    def GetSecrets(s,n): return {n:{'psk':S(s.secrets)}} if s.secrets else {}
    @dbus.service.method(I,'a{sa{sv}}')
    def Update(s,d):
        log('update'); s.secrets=str(d.get('802-11-wireless-security',{}).get('psk',s.secrets)); s.data=d; s.Updated()
    @dbus.service.method(I,'a{sa{sv}}ua{sv}','a{sv}')
    def Update2(s,d,f,a):
        log('update2'); s.secrets=str(d.get('802-11-wireless-security',{}).get('psk',s.secrets)); s.data=d; s.Updated(); return {}
    @dbus.service.method(I)
    def ClearSecrets(s): s.secrets=''
    @dbus.service.method(I)
    def Delete(s):
        log('delete',s.path); del cons[s.path]; s.Removed(); setc.ConnectionRemoved(O(s.path)); setc.cambia(setc.I,Connections=ao(cons))
        dev.cambia(NM+'.Device',AvailableConnections=ao(cons)); s.remove_from_connection()
    @dbus.service.signal(I)
    def Updated(s): pass
    @dbus.service.signal(I)
    def Removed(s): pass
cons={}; n=[0]
def nueva(data,ap):
    n[0]+=1; p=R+'/Settings/%d'%n[0]
    ssid=aps[str(ap)].ifaces[NM+'.AccessPoint']['Ssid'] if str(ap)!='/' else data['802-11-wireless']['ssid']
    d={k:dict(v) for k,v in data.items()}
    d.setdefault('connection',{}).update({'id':S(bytes(ssid).decode()),'uuid':S('00000000-0000-0000-0000-%012d'%n[0]),'type':S('802-11-wireless')})
    d.setdefault('802-11-wireless',{})['ssid']=ssid
    secrets=str(d.get('802-11-wireless-security',{}).get('psk',''))
    c=Con(p,{NM+'.Settings.Connection':{'Unsaved':B(False),'Flags':U(0),'Filename':S('')}}); c.data=dbus.Dictionary(d,signature='sa{sv}'); c.secrets=secrets; cons[p]=c
    setc.NewConnection(O(p)); setc.cambia(setc.I,Connections=ao(cons)); dev.cambia(NM+'.Device',AvailableConnections=ao(cons))
    return c
class Active(Obj):
    @dbus.service.signal(NM+'.Connection.Active','uu')
    def StateChanged(s,a,b): pass
class Device(Obj):
    @dbus.service.method(NM+'.Device')
    def Disconnect(s): log('disconnect'); baja(2,39)
    @dbus.service.signal(NM+'.Device','uuu')
    def StateChanged(s,a,b,c): pass
    @dbus.service.method(NM+'.Device.Wireless','a{sv}')
    def RequestScan(s,o):
        for i,nombre,rsn in ((8,'Sotano',0x188),(9,'Sotano3',0x488)):
            p=R+'/AccessPoint/%d'%i
            if nombre.encode() in [bytes(x) for x in o.get('ssids',[])] and p not in aps:
                log('scan',nombre); ap(i,nombre,True,70,rsn); dev.cambia(NM+'.Device.Wireless',AccessPoints=ao(aps)); s.AccessPointAdded(O(p))
    @dbus.service.method(NM+'.Device.Wireless','','ao')
    def GetAllAccessPoints(s): return ao(aps)
    @dbus.service.method(NM+'.Device.Wireless','','ao')
    def GetAccessPoints(s): return ao(aps)
    @dbus.service.signal(NM+'.Device.Wireless','o')
    def AccessPointAdded(s,p): pass
    @dbus.service.signal(NM+'.Device.Wireless','o')
    def AccessPointRemoved(s,p): pass
act=[None]
def estado(st,reason):
    old=dev.ifaces[NM+'.Device']['State']
    dev.cambia(NM+'.Device',State=U(st),StateReason=dbus.Struct((U(st),U(reason)),signature='uu')); dev.StateChanged(st,old,reason)
def baja(st_a_reason,dev_reason,final=30):
    a=act[0]
    if not a: return
    act[0]=None
    a.cambia(NM+'.Connection.Active',State=U(3)); a.StateChanged(3,st_a_reason); a.cambia(NM+'.Connection.Active',State=U(4)); a.StateChanged(4,st_a_reason)
    if final==120: estado(120,dev_reason)
    estado(30,dev_reason)
    dev.cambia(NM+'.Device',ActiveConnection=O('/')); dev.cambia(NM+'.Device.Wireless',ActiveAccessPoint=O('/'))
    man.cambia(NM,ActiveConnections=ao([]))
def activa(c,ap,psk):
    baja(2,39)
    n[0]+=1; p=R+'/ActiveConnection/%d'%n[0]
    a=Active(p,{NM+'.Connection.Active':{'Connection':O(c.path),'State':U(1),'Devices':ao([dev.path]),'Id':c.data['connection']['id'],'Uuid':c.data['connection']['uuid'],'Type':S('802-11-wireless'),'SpecificObject':O(ap),'StateFlags':U(0)}})
    act[0]=a
    def sube():
        man.cambia(NM,ActiveConnections=ao([p])); dev.cambia(NM+'.Device',ActiveConnection=O(p)); estado(40,0); estado(50,0)
    def fin():
        if act[0] is not a: return
        oculta=bool(c.data['802-11-wireless'].get('hidden'))
        nombre=bytes(c.data['802-11-wireless']['ssid'])
        sae=str(c.data.get('802-11-wireless-security',{}).get('key-mgmt',''))=='sae'
        if oculta and nombre!=(b'Sotano3' if sae else b'Sotano'):
            estado(120,53); baja(3,53); return
        if (WIFI=='badpass' or oculta) and psk!='' and psk!='correcta1':
            estado(60,0); estado(120,7); baja(3,7)
        else:
            a.cambia(NM+'.Connection.Active',State=U(2)); a.StateChanged(2,0); dev.cambia(NM+'.Device.Wireless',ActiveAccessPoint=O(ap)); estado(100,0)
            if WIFI=='drop': GLib.timeout_add(3000,lambda: baja(3,53) and False)
    GLib.timeout_add(100,lambda: sube() and False); GLib.timeout_add(1200,lambda: fin() and False)
    return a
name=dbus.service.BusName(NM,bus)
man=Manager(R,{NM:{'Devices':ao([R+'/Devices/1']),'AllDevices':ao([R+'/Devices/1']),'WirelessEnabled':B(WIFI!='rfkill'),'WirelessHardwareEnabled':B(WIFI!='rfkill'),'NetworkingEnabled':B(True),'Connectivity':U(2 if WIFI=='portal' else 4),'ConnectivityCheckAvailable':B(True),'ConnectivityCheckEnabled':B(True),'ActiveConnections':ao([]),'State':U(20),'Version':S('1.52.0')}})
setc=Settings(R+'/Settings',{NM+'.Settings':{'Connections':ao([]),'CanModify':B(True)}})
aps={}
def ap(i,ssid,sec,st,rsn=0x188):
    p=R+'/AccessPoint/%d'%i
    aps[p]=Obj(p,{NM+'.AccessPoint':{'Ssid':dbus.ByteArray(ssid.encode()),'Strength':dbus.Byte(st),'Flags':U(1 if sec else 0),'WpaFlags':U(0),'RsnFlags':U(rsn if sec else 0),'Mode':U(2),'Frequency':U(2412),'HwAddress':S('AA:BB:CC:DD:EE:%02d'%i),'MaxBitrate':U(54000),'LastSeen':dbus.Int32(1)}})
ap(1,'Casa "de" Ana \U0001F3E0 <b>x</b>',True,90)
ap(2,"Café O'Brien $(id)",False,60)
ap(3,'Vecino',True,40)
dev=Device(R+'/Devices/1',{NM+'.Device':{'DeviceType':U(2),'Interface':S('wlan0'),'IpInterface':S('wlan0'),'HwAddress':S('11:22:33:44:55:66'),'State':U(30),'StateReason':dbus.Struct((U(30),U(0)),signature='uu'),'Managed':B(True),'Autoconnect':B(True),'AvailableConnections':ao([]),'ActiveConnection':O('/'),'Udi':S('/sys/x'),'Driver':S('x'),'Capabilities':U(1),'Ip4Config':O('/'),'Real':B(True)},
  NM+'.Device.Wireless':{'AccessPoints':ao(aps),'ActiveAccessPoint':O('/'),'Mode':U(2),'Bitrate':U(0),'HwAddress':S('11:22:33:44:55:66'),'PermHwAddress':S('11:22:33:44:55:66'),'WirelessCapabilities':U(0x3f),'LastScan':dbus.Int64(1)}})
log('listo')
GLib.MainLoop().run()
