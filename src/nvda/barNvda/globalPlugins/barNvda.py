"""NVDA global plugin: read only accessibility messages from BAR's local log."""
import os
import time
import globalPluginHandler
import wx
import ui
import speech
import synthDriverHandler
import api
from logHandler import log

LOG_PATH = r'C:\Program Files\Beyond-All-Reason\data\infolog.txt'
FAST_PATH = r'C:\Program Files\Beyond-All-Reason\data\LuaUI\Config\bar_nvda_speech.txt'
REQUEST_PATH = os.path.join(os.path.dirname(FAST_PATH), 'bar_nvda_resource_request.txt')
MARKER = '[BAR_NVDA] '
PREF_PATH = r'C:\Program Files\Beyond-All-Reason\data\LuaUI\Config\bar_nvda_accessibility.ini'
GAME_APPS = ('spring', 'recoil', 'beyond-all-reason')
# Mirrors the definitions in bar_nvda_settings_ui.lua; only speech keys change NVDA behaviour.
BOUNDS = {'speechRate':(0,100,50),'speechVolume':(0,100,100),'gameVolume':(0,100,100),
    'interruptSpeech':(0,1,1),'verbosity':(0,1,1),'liveUpdates':(0,1,1),'liveInterval':(50,500,100),
    'completionAlerts':(0,1,1),'damageAlerts':(0,1,1),'enemyAlerts':(0,1,1),'economyAlerts':(0,1,1),
    'idleAlerts':(0,1,1),'chatAlerts':(0,1,1),'terrainDetails':(0,1,1),
    'cursorStep':(16,512,128),'scannerAutoCenter':(0,1,0),'autoReadyFocus':(0,1,0),'launchFullVolume':(0,1,1)}

class GlobalPlugin(globalPluginHandler.GlobalPlugin):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._prefs = {key:bounds[2] for key,bounds in BOUNDS.items()}
        synth = synthDriverHandler.getSynth()
        if synth:
            self._prefs['speechRate'] = synth.rate
            self._prefs['speechVolume'] = synth.volume
        try:
            with open(PREF_PATH, 'r', encoding='utf-8') as stream:
                self._updatePrefs(stream.read().replace('\n',';'))
        except OSError:
            try:
                with open(PREF_PATH, 'w', encoding='utf-8') as stream:
                    stream.write(''.join(f'{key}={value}\n' for key,value in self._prefs.items()))
            except OSError:
                pass
        self._originalSynth = None
        self._active = False
        self._lastNav = 0.0
        self._pendingLive = None
        self._pendingEvents = []
        try:
            self._active = api.getForegroundObject().appModule.appName.lower() in GAME_APPS
        except Exception:
            pass
        self._applyProfile()
        self._path = FAST_PATH if os.path.exists(FAST_PATH) else LOG_PATH
        self._offset = os.path.getsize(self._path) if os.path.exists(self._path) else 0
        self._signature = self._header()
        self._partial = b''
        self._mtime = None
        self._closed = False
        self._timer = wx.CallLater(20 if self._active else 200, self._poll)
        log.info('BAR NVDA bridge loaded; monitoring marked accessibility messages')

    __gestures = {"kb:f2": "resources"}

    def script_resources(self, gesture):
        try:
            active = api.getForegroundObject().appModule.appName.lower() in GAME_APPS
        except Exception:
            active = False
        if not active:
            gesture.send()
            return
        try:
            with open(REQUEST_PATH, 'w', encoding='ascii') as stream:
                stream.write(str(time.time()))
        except OSError:
            log.exception('BAR resource request could not be written')
            ui.message('Could not request resources. Check BAR data folder access.')

    script_resources.__doc__ = 'Read current BAR metal and energy amounts'

    def _updatePrefs(self, text):
        for field in text.split(';'):
            key, sep, value = field.strip().partition('=')
            if not sep or key not in BOUNDS:
                continue
            try:
                number = int(value)
            except ValueError:
                continue
            low, high, _ = BOUNDS[key]
            self._prefs[key] = max(low,min(high,number))
        if not self._prefs['liveUpdates'] and hasattr(self,'_pendingLive'):
            self._pendingLive = None

    def _applyProfile(self):
        synth = synthDriverHandler.getSynth()
        if not synth:
            return
        if self._active:
            if self._originalSynth is None or self._originalSynth[0] is not synth:
                self._originalSynth = (synth, synth.rate, synth.volume)
            if synth.rate != self._prefs['speechRate']:
                synth.rate = self._prefs['speechRate']
            if synth.volume != self._prefs['speechVolume']:
                synth.volume = self._prefs['speechVolume']
        elif self._originalSynth is not None:
            original, rate, volume = self._originalSynth
            if synth is original:
                synth.rate, synth.volume = rate, volume
            self._originalSynth = None

    def event_foreground(self, obj, nextHandler):
        nextHandler()
        self._active = getattr(getattr(obj,'appModule',None),'appName','').lower() in GAME_APPS
        self._applyProfile()
        if not self._active:
            self._pendingLive = None
            self._pendingEvents = []
        if hasattr(self,'_timer') and not self._closed:
            self._timer.Stop()
            self._timer = wx.CallLater(20 if self._active else 200, self._poll)

    def _deliver(self, text, navigation=False):
        if not self._active:
            return
        if self._prefs['interruptSpeech']:
            speech.cancelSpeech()
        ui.message(text)
        if navigation:
            self._lastNav = time.monotonic()
        log.debug('BAR NVDA delivered speech and braille: %s', text)

    def _flushPending(self):
        if self._active and time.monotonic()-self._lastNav >= 0.25:
            messages=list(self._pendingEvents)
            if self._pendingLive:
                messages.append(self._pendingLive)
            self._pendingEvents = []
            self._pendingLive = None
            if messages:
                self._deliver('. '.join(messages))

    def _header(self):
        try:
            with open(self._path, 'rb') as stream:
                return stream.read(128)
        except OSError:
            return b''

    def _poll(self):
        if self._closed:
            return
        try:
            if self._path != FAST_PATH and os.path.exists(FAST_PATH):
                self._path = FAST_PATH
                self._offset = 0
                self._signature = b''
                self._partial = b''
                log.info('BAR NVDA switched to immediate speech file')
            stat = os.stat(self._path)
            size = stat.st_size
            if size == self._offset and stat.st_mtime_ns == self._mtime:
                self._flushPending()
                return
            self._mtime = stat.st_mtime_ns
            signature = self._header()
            if size < self._offset or (self._signature and not signature.startswith(self._signature)):
                self._offset = 0
                self._partial = b''
            self._signature = signature
            with open(self._path, 'rb') as stream:
                stream.seek(self._offset)
                data = stream.read(262144)
                self._offset = stream.tell()
            lines = (self._partial + data).split(b'\n')
            self._partial = lines.pop()[-16384:]
            messages = []
            requestedScan = None
            for raw in lines:
                line = raw.decode('utf-8', errors='replace')
                if self._path == FAST_PATH and line.startswith('[BAR_NVDA_SETTINGS] '):
                    self._updatePrefs(line.split('] ',1)[1])
                    self._applyProfile()
                    continue
                if line.startswith('[BAR_NVDA_SCAN] '):
                    requestedScan = line.split('] ',1)[1].strip()[:4000]
                    continue
                if line.startswith('[BAR_NVDA_LIVE] '):
                    if self._active and self._prefs['liveUpdates']:
                        self._pendingLive = line.split('] ',1)[1].strip()[:1000]
                    continue
                if line.startswith('[BAR_NVDA_EVENT] '):
                    if self._active:
                        self._pendingEvents.append(line.split('] ',1)[1].strip()[:1000])
                    continue
                if MARKER in line:
                    text = line.split(MARKER, 1)[1].strip()[:4000]
                    if text:
                        messages.append(text)
            if requestedScan:
                self._deliver(requestedScan,navigation=True)
            elif messages:
                # Drop superseded rapid-navigation labels, keeping the newest focus.
                self._deliver(messages[-1],navigation=True)
            self._flushPending()
        except OSError:
            pass
        except Exception:
            log.exception('BAR NVDA log reader failed')
        finally:
            if not self._closed:
                self._timer = wx.CallLater(20 if self._active else 200, self._poll)

    def terminate(self):
        self._closed = True
        self._timer.Stop()
        self._active = False
        self._applyProfile()
        super().terminate()
