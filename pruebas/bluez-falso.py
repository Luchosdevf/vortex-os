"""BlueZ de mentira para pruebas/bluetooth.sh: se registra como org.bluez en el bus que se le dé como «del sistema».
F_ADAPTER=on|off|blocked|none  F_PAIR=ok|fail  F_CONN=ok|fail  F_DISC=ok|fail  F_PUESTO=1"""
import dbus, dbus.service, sys, os
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True)
bus = dbus.SystemBus()
P='org.freedesktop.DBus.Properties'; OM='org.freedesktop.DBus.ObjectManager'
ADAPTER=os.environ.get('F_ADAPTER','on'); PAIR=os.environ.get('F_PAIR','ok'); CONN=os.environ.get('F_CONN','ok'); DISC=os.environ.get('F_DISC','ok')
objs={}
def log(*a): print('bluez',*a,flush=True)
class Err(dbus.DBusException):
    def __init__(s,n,m): super().__init__(m); s._dbus_error_name='org.bluez.Error.'+n
class Obj(dbus.service.Object):
    def __init__(s,path,ifaces):
        s.path=path; s.ifaces=ifaces; objs[path]=s; super().__init__(bus,path)
    @dbus.service.method(P,'ss','v')
    def Get(s,i,n): return s.ifaces[i][n]
    @dbus.service.method(P,'s','a{sv}')
    def GetAll(s,i): return s.ifaces.get(i,{})
    @dbus.service.method(P,'ssv')
    def Set(s,i,n,v):
        log('set',s.path,n,v)
        if n=='Powered' and ADAPTER=='blocked' and v: raise Err('Failed','Blocked')
        s.cambia(i,n,v)
        if n=='Powered': s.cambia(i,'PowerState','on' if v else 'off')
    @dbus.service.signal(P,'sa{sv}as')
    def PropertiesChanged(s,i,c,inv): pass
    def cambia(s,i,n,v):
        s.ifaces[i][n]=v; s.PropertiesChanged(i,{n:v},[])
class Raiz(dbus.service.Object):
    @dbus.service.method(OM,'','a{oa{sa{sv}}}')
    def GetManagedObjects(s): return {dbus.ObjectPath(p):o.ifaces for p,o in objs.items()}
class Adapter(Obj):
    @dbus.service.method('org.bluez.Adapter1')
    def StartDiscovery(s): s.cambia('org.bluez.Adapter1','Discovering',dbus.Boolean(True))
    @dbus.service.method('org.bluez.Adapter1')
    def StopDiscovery(s): s.cambia('org.bluez.Adapter1','Discovering',dbus.Boolean(False))
    @dbus.service.method('org.bluez.Adapter1','o')
    def RemoveDevice(s,p): log('remove',p)
D='org.bluez.Device1'
class Device(Obj):
    @dbus.service.method(D,async_callbacks=('ok','ko'))
    def Pair(s,ok,ko):
        log('pair',s.path,PAIR)
        def fin():
            if PAIR=='fail': ko(Err('AuthenticationFailed','Authentication Failed'))
            else:
                s.cambia(D,'Paired',dbus.Boolean(True)); s.cambia(D,'Bonded',dbus.Boolean(True)); ok()
        if PAIR!='hang': GLib.timeout_add(1000,lambda: fin() and False)
    @dbus.service.method(D)
    def CancelPairing(s): log('cancel')
    @dbus.service.method(D,async_callbacks=('ok','ko'))
    def Connect(s,ok,ko):
        log('connect',s.path,CONN)
        def fin():
            if CONN=='fail': ko(Err('Failed','br-connection-page-timeout'))
            else: s.cambia(D,'Connected',dbus.Boolean(True)); ok()
        GLib.timeout_add(1000,lambda: fin() and False)
    @dbus.service.method(D,async_callbacks=('ok','ko'))
    def Disconnect(s,ok,ko):
        log('disconnect',DISC)
        if DISC=='fail': ko(Err('Failed','Failed'))
        else: s.cambia(D,'Connected',dbus.Boolean(False)); ok()
class Am(dbus.service.Object):
    @dbus.service.method('org.bluez.AgentManager1','os')
    def RegisterAgent(s,a,b): pass
    @dbus.service.method('org.bluez.AgentManager1','o')
    def RequestDefaultAgent(s,a): pass
name=dbus.service.BusName('org.bluez',bus)
Raiz(bus,'/'); Am(bus,'/org/bluez')
B=dbus.Boolean
if ADAPTER!='none':
    on=ADAPTER=='on'
    Adapter('/org/bluez/hci0',{'org.bluez.Adapter1':{'Address':'00:11:22:33:44:55','Name':'pc','Alias':'pc','Class':dbus.UInt32(0),'Powered':B(on),'PowerState':'on' if on else ('off-blocked' if ADAPTER=='blocked' else 'off'),'Discoverable':B(False),'DiscoverableTimeout':dbus.UInt32(0),'Pairable':B(True),'PairableTimeout':dbus.UInt32(0),'Discovering':B(False),'UUIDs':dbus.Array([],signature='s')}})
    def dev(n,alias,paired,conn=False):
        mac='AA:BB:CC:00:00:0%d'%n
        Device('/org/bluez/hci0/dev_'+mac.replace(':','_'),{D:{'Address':mac,'Name':alias,'Alias':alias,'Icon':'audio-headset','Paired':B(paired),'Bonded':B(paired),'Trusted':B(False),'Blocked':B(False),'Connected':B(conn),'WakeAllowed':B(False),'Adapter':dbus.ObjectPath('/org/bluez/hci0'),'UUIDs':dbus.Array([],signature='s')}})
    dev(1,'Buds <b>"de" Ana</b> \U0001F3A7 $(id)',False)
    dev(2,'Bocina vieja',True)
    if os.environ.get('F_PUESTO'): dev(3,'Puesto',True,True)
log('listo')
GLib.MainLoop().run()
