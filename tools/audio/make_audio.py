#!/usr/bin/env python3
"""Every sound in the game, made from scratch: make_audio.py <out dir> [name...]   (numpy, scipy, ffmpeg, fluidsynth)
The music and jingles are original scores played with the FluidR3 GM sound font (MIT licence, Debian package
fluid-soundfont-gm); the effects are synthesised here. Output: Ogg Vorbis."""
import sys, os, subprocess, struct, tempfile, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
SR = 44100; SF = '/usr/share/sounds/sf2/FluidR3_GM.sf2'
rng = np.random.default_rng(7)
# ---------- synthesis ----------
def T(d): return np.arange(int(d*SR))/SR
def noise(d): return rng.standard_normal(int(d*SR))
def filt(x, lo=None, hi=None, o=2):
    if lo and hi: s = butter(o, [lo, hi], 'band', fs=SR, output='sos')
    elif lo: s = butter(o, lo, 'high', fs=SR, output='sos')
    else: s = butter(o, hi, 'low', fs=SR, output='sos')
    return sosfilt(s, x)
def dec(d, tau, att=.001): t = T(d); return np.minimum(t/att, 1)*np.exp(-t/tau)
def modes(d, fs, taus, amps): t = T(d); return sum(a*np.sin(2*np.pi*f*t+i)*np.exp(-t/k) for i, (f, k, a) in enumerate(zip(fs, taus, amps)))
def sweep(d, f0, f1, curve=1.): t = T(d); f = f0+(f1-f0)*(t/d)**curve; return np.sin(2*np.pi*np.cumsum(f)/SR)
def mix(d, *parts):  # (time, signal, gain)
    o = np.zeros(int(d*SR))
    for at, s, g in parts:
        i = int(at*SR); n = min(len(s), len(o)-i); o[i:i+n] += s[:n]*g
    return o
def room(x, d=.35, wet=.18, tone=3500):
    ir = filt(noise(d), hi=tone)*np.exp(-T(d)/(d/4)); ir /= np.sqrt((ir**2).sum()); y = fftconvolve(np.pad(x, (0, len(ir))), ir)[:len(x)+len(ir)]; return np.pad(x, (0, len(ir)))+wet*y
def bell(f, d=1., tau=.35, g=1.): return g*modes(d, [f, f*2.76, f*5.4, f*2.0], [tau, tau*.45, tau*.2, tau*.6], [1, .35, .15, .2])
# ---------- effects ----------
def wood(f, bright): return lambda: room(mix(.3, (0, modes(.25, [f, f*1.83, f*2.9, f*4.3], [.05, .035, .02, .012], [1, .6, .35, .2]), .8), (0, filt(noise(.05), 800, bright)*dec(.05, .008), .8)), .2, .12)
def hammer(f): return lambda: room(mix(.35, (0, modes(.3, [f, f*2.1, f*3.4], [.045, .025, .015], [1, .5, .3]), .9), (0, modes(.3, [2350*f/420, 3710*f/420], [.05, .03], [1, .6]), .16), (0, filt(noise(.04), 1200, 6000)*dec(.04, .006), .7)), .2, .12)
def pick(f): return lambda: room(mix(.4, (0, modes(.35, [f, f*1.51, f*2.63, f*3.9], [.07, .05, .03, .02], [1, .7, .5, .3]), .4), (0, filt(noise(.06), 1500, 9000)*dec(.06, .01), .8), (.035, filt(noise(.15), 900, 4000)*dec(.15, .04), .25)), .25, .15)
def rustle(): return mix(.3, *[(a, filt(noise(.12), 1800, 7500)*np.hanning(int(.12*SR)), g) for a, g in ((0, .5), (.08, .9), (.16, .4))])
def sword(f): return lambda: room(mix(.6, (0, filt(noise(.12), 1500, 7000)*np.hanning(int(.12*SR)), .35), (.05, modes(.5, [f, f*1.48, f*2.09, f*2.77, f*3.61], [.14, .11, .09, .06, .04], [1, .8, .7, .5, .35]), .32), (.05, filt(noise(.05), 2500, 11000)*dec(.05, .008), .9), (.05, modes(.12, [190, 310], [.03, .02], [1, .5]), .5)), .3, .15)
def club(f): return lambda: room(mix(.4, (0, filt(noise(.1), 400, 2500)*np.hanning(int(.1*SR)), .25), (.05, sweep(.22, f*1.8, f*.7, .5)*dec(.22, .06), 1.), (.05, filt(noise(.07), 300, 2600)*dec(.07, .015), .9)), .2, .12)
def arrow(k): return lambda: room(mix(.4, (0, modes(.18, [196*k, 392*k, 590*k], [.045, .03, .02], [1, .5, .3]), .7), (.01, filt(noise(.2), 2200*k, 8000)*dec(.2, .06, .02), .55), (.22, modes(.12, [240*k, 510*k], [.025, .015], [1, .6]), .5)), .2, .1)
def fire():
    n = noise(.6); return room(mix(.7, (0, filt(n, 250, 1600)*dec(.6, .16, .05), 1.2), (0, filt(n, 1600, 6000)*dec(.6, .09, .03), .5), (0, sweep(.4, 320, 90, .6)*dec(.4, .12, .03), .6)), .4, .2)
def dark(): t = T(.6); return room(mix(.7, (0, sweep(.55, 520, 130, .7)*(1+.6*np.sin(2*np.pi*31*t[:int(.55*SR)]))*dec(.55, .17, .02), .7), (0, filt(noise(.5), 300, 1200)*dec(.5, .12, .03), .6)), .5, .3)
def heal(): return room(mix(1.2, *[(i*.07, bell(f, .9, .28), .4) for i, f in enumerate((659.3, 880, 1108.7, 1318.5))], (0, filt(noise(.5), 5000, 11000)*np.hanning(int(.5*SR)), .10)), .7, .3)
def spell(): return room(mix(1.5, (0, sweep(.6, 180, 900, 2.)*np.hanning(int(.6*SR)), .5), (0, filt(noise(.6), 700, 5000)*(T(.6)/.6)**2, .35), *[(.55+i*.05, bell(f, .8, .3), .4) for i, f in enumerate((587.3, 880, 1174.7, 1760))], (.55, sweep(.5, 150, 60)*dec(.5, .14), .9)), .8, .3)
def grunt(f, d, rough): # a creature's voice: a buzzy tone through two mouth resonances
    return lambda: _voice(f, d, rough)
def _voice(f, d, rough):
    t = T(d); p = np.cumsum(f*(1.25-.6*t/d)*(1+.05*rough*filt(noise(d), hi=60)*8))/SR; s = 2*(p % 1)-1; s = s*(1+.5*np.sin(2*np.pi*27*rough*t))+.25*noise(d)
    e = np.minimum(t/.03, 1)*np.clip((d-t)/(d*.6), 0, 1); return room((filt(s, 350, 800)*1.+filt(s, 1000, 1700)*.6+filt(s, 80, 260)*.5)*e, .3, .15)
def crumble(): return room(mix(1.7, (0, sweep(.7, 110, 38, .6)*dec(.7, .22), 1.3), (0, filt(noise(1.4), 90, 900)*dec(1.4, .35, .01), 1.4), *[(a, modes(.15, [f, f*1.7, f*2.6], [.03, .02, .012], [1, .6, .4]), g) for a, f, g in zip(rng.uniform(.05, 1.1, 14), rng.uniform(150, 700, 14), np.linspace(.6, .2, 14))]), .6, .25)
def place(): return room(mix(.45, (0, sweep(.25, 150, 60, .5)*dec(.25, .06), 1.1), (0, filt(noise(.1), 200, 1800)*dec(.1, .025), .8), (.09, modes(.15, [330, 610], [.03, .02], [1, .5]), .35)), .25, .15)
def click(): return mix(.09, (0, modes(.08, [900, 1650], [.012, .008], [1, .5]), .7), (0, filt(noise(.02), 1500, 6000)*dec(.02, .003), .5))
def deposit(): return mix(.25, (0, modes(.15, [430, 790], [.025, .015], [1, .5]), .6), (.06, modes(.15, [520, 960], [.025, .015], [1, .5]), .5))
def denied(): return mix(.3, (0, modes(.12, [196, 392], [.05, .03], [1, .4]), .7), (.12, modes(.16, [147, 294], [.06, .03], [1, .4]), .8))
# ---------- scores ----------
N = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
def p(n): return 12*(int(n[-1])+1)+N[n[0]]+n.count('#')-n.count('b')
def play(tracks, bpm, length, gain=.7):
    """tracks: [(program, channel, volume, pan, [(beat, note, beats, velocity)])] -> stereo samples"""
    def vl(x):
        o = [x & 127]
        while x > 127: x >>= 7; o.insert(0, 128 | x & 127)
        return bytes(o)
    def trk(ev):
        ev.sort(key=lambda e: (e[0], e[1][0] >> 4 != 8)); o = b''; last = 0
        for at, b in ev: o += vl(at-last)+b; last = at
        o += vl(0)+b'\xff\x2f\x00'; return b'MTrk'+struct.pack('>I', len(o))+o
    out = [trk([(0, b'\xff\x51\x03'+struct.pack('>I', int(6e7/bpm))[1:])])]
    for prog, ch, vol, pan, notes in tracks:
        ev = [(0, bytes([0xC0 | ch, prog])), (0, bytes([0xB0 | ch, 7, vol])), (0, bytes([0xB0 | ch, 10, pan])), (0, bytes([0xB0 | ch, 91, 70]))]
        for at, n, d, v in notes:
            n = p(n) if isinstance(n, str) else n; a = max(0, int((at+rng.normal(0, .008))*480)); ev += [(a, bytes([0x90 | ch, n, int(np.clip(v+rng.normal(0, 4), 1, 127))])), (a+max(20, int(d*480*.95)), bytes([0x80 | ch, n, 0]))]
        out.append(trk(ev))
    with tempfile.TemporaryDirectory() as td:
        open(td+'/a.mid', 'wb').write(b'MThd'+struct.pack('>IHHH', 6, 1, len(out), 480)+b''.join(out))
        subprocess.run(['fluidsynth', '-ni', '-g', str(gain), '-R', '1', '-C', '0', '-r', str(SR), '-F', td+'/a.wav', SF, td+'/a.mid'], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        x = wavfile.read(td+'/a.wav')[1]/32768.
    n = int(length*SR); return x[:n] if len(x) >= n else np.pad(x, ((0, n-len(x)), (0, 0)))
def seq(at, s, vel=80, up=0):
    o = []
    for w in s.split():
        n, d = w.split(':'); d = float(d)
        if n != '-': o.append((at, p(n)+up, d, vel))
        at += d
    return o
def fanfare(notes, chord, at, d=1.6):
    return play([(56, 0, 95, 60, notes), (60, 1, 100, 70, [(at, c, 3, 92) for c in chord]), (47, 2, 110, 64, [(at, p(chord[0])-12, 1, 105)])], 150, d)
def level_up(): return play([(46, 0, 115, 64, seq(0, 'D5:.25 F#5:.25 A5:.25 D6:1.5', 100)), (9, 1, 80, 64, seq(.75, 'D6:1.5', 90)), (56, 2, 60, 64, seq(.75, 'A4:1 ', 70))], 150, 1.3)
def build_done(): return play([(24, 0, 115, 60, seq(0, 'G4:.25 C5:.25 E5:.5', 100)), (46, 1, 100, 70, seq(.5, 'G5:1.5 ', 95)+seq(.5, 'C5:1.5', 85))], 150, 1.2)
def upgrade_done(): return fanfare(seq(0, 'G4:.33 C5:.33 E5:.34 G5:1.5', 92), ['C4', 'E4', 'G4'], 1, 1.8)
def train_ready(): return play([(56, 0, 85, 64, seq(0, 'A4:.25 A4:.25 D5:1', 88))], 160, .9)
def horn(): return play([(60, 0, 120, 50, seq(0, 'D3:1 A3:3', 112)), (60, 1, 120, 78, seq(0, 'D3:1 A3:3', 105)), (58, 2, 90, 64, seq(0, 'D2:1 D2:3', 100)), (47, 3, 115, 64, seq(0, 'D2:.5 D2:.5 D2:1', 110))], 100, 2.9)
def alarm(): return play([(14, 0, 120, 64, seq(0, 'A4:.75 A4:.75 A4:1.5', 112))], 150, 1.7)
def victory(): return play([(56, 0, 105, 58, seq(0, 'G4:.33 G4:.33 G4:.34 C5:1 G4:.5 C5:.5 E5:1 D5:.5 E5:.5 G5:3', 100)), (60, 1, 105, 74, [(b, n, d, 92) for b, d, c in ((1, 2, 'C4 E4 G4'), (3, 1, 'F4 A4 C4'), (4, 1, 'G4 B4 D4'), (5, 3, 'C4 E4 G4 C5')) for n in c.split()]), (48, 2, 90, 64, [(b, n, d, 80) for b, d, c in ((1, 2, 'C3 G3 E4'), (3, 1, 'F3 A3'), (4, 1, 'G3 B3'), (5, 3, 'C3 G3 C4 E4')) for n in c.split()]), (47, 3, 115, 64, seq(1, 'C3:2 F2:1 G2:1 C3:3', 108))], 120, 5.2)
def defeat(): return play([(48, 0, 115, 64, [(b, n, d, 82) for b, d, c in ((0, 2, 'D3 A3 F4'), (2, 2, 'C3 G3 E4'), (4, 5, 'A2 E3 C4')) for n in c.split()]), (42, 1, 120, 60, seq(0, 'A4:1.5 G4:.5 G4:1.5 F4:.5 E4:4', 92)), (47, 2, 105, 64, seq(0, 'D2:4 A2:4', 90))], 84, 6.2)
def roar(): return room(mix(1.5, (0, _voice(70, 1.2, 1.4), 1.2), (.02, _voice(104, 1.1, 1.1), .6), (0, filt(noise(1.2), 60, 400)*np.hanning(int(1.2*SR)), .8)), .7, .3)
def whistle(notes, d):
    """Someone whistling: [(start, note, length)] -> a nearly pure tone that scoops into each note, with breath and a little vibrato."""
    n = int(d*SR); t = np.arange(n)/SR; f = np.zeros(n); a = np.zeros(n); drift = filt(rng.standard_normal(n), hi=6)*60
    for k, (at, note, ln) in enumerate(notes):
        i, e = int(at*SR), min(n, int((at+ln)*SR)); u = t[i:e]-at; hz = 440*2**((p(note)-69)/12)
        end = i if k+1 == len(notes) else int(notes[k+1][0]*SR)
        vib = 1+.011*np.sin(2*np.pi*5.8*u)*np.clip((u-.16)/.15, 0, 1); f[i:] = hz; f[i:e] = hz*vib*(1-.07*np.exp(-u/.018))
        a[i:e] = np.maximum(a[i:e], np.minimum(u/.018, 1)*np.clip((ln-u)/.035, 0, 1)*(.85+.15*np.exp(-u/.08)))
    f[:int(notes[0][0]*SR)] = f[int(notes[0][0]*SR)]; f *= 1+.0025*drift; ph = 2*np.pi*np.cumsum(f)/SR
    breath = filt(rng.standard_normal(n), 900, 5000); return a*(np.sin(ph)+.06*np.sin(2*ph)+.015*np.sin(3*ph)+.05*breath*(1+np.sin(ph)))
def jingle():
    """3.3 s, in step with BootScreen.gd: he lands at 0.30, the tune skips along, its high point is the thumbs up at 1.18.
    An original melody, whistled, in the spirit of early sound cartoons."""
    tune = [(.34, 'G5', .10), (.45, 'C6', .18), (.65, 'D6', .10), (.76, 'E6', .17), (.96, 'D6', .09), (1.07, 'E6', .09), (1.18, 'G6', .30), (1.52, 'F6', .10), (1.63, 'D6', .18), (1.83, 'B5', .10), (1.94, 'C6', .18), (2.14, 'E6', .10), (2.25, 'G6', .10), (2.36, 'C7', .62)]
    w = room(whistle(tune, 3.1), .5, .22, 5000)[:int(3.3*SR)]; w = np.pad(w, (0, int(3.3*SR)-len(w))); w /= np.abs(w).max()
    b = mix(3.3, (.30, sweep(.2, 170, 70, .5)*dec(.2, .05), .8), (.30, filt(noise(.1), 250, 2000)*dec(.1, .02), .5), (.78, sweep(.15, 190, 90, .5)*dec(.15, .04), .55)); return w+.45*b/np.abs(b).max()
def music():
    """The background track: a calm medieval dance in D dorian, 60 bars of 3/4, loops without a seam."""
    A = 'D5:1.5 E5:.5 F5:1  E5:1.5 D5:.5 C5:1  D5:1 A4:2  A4:1 C5:1 E5:1  F5:1.5 E5:.5 D5:1  E5:1 C5:1 G4:1  A4:1.5 B4:.5 C5:1  D5:3'
    A2 = 'D5:1 F5:.5 E5:.5 D5:1  E5:1 G5:1 E5:1  F5:1 E5:.5 D5:.5 A4:1  C5:1.5 B4:.5 A4:1  F5:1 A5:1 F5:1  E5:1.5 D5:.5 C5:1  E5:1 D5:.5 C5:.5 B4:1  D5:3'
    B = 'A5:2 G5:1  G5:1 E5:1 C5:1  D5:1.5 E5:.5 B4:1  F5:1 E5:.5 D5:.5 A4:1  C5:1 F5:1 A5:1  G5:1.5 F5:.5 E5:1  E5:1 C5:.5 D5:.5 E5:1  D5:3'
    C = 'A4:3  G4:2 E4:1  F4:2 A4:1  E4:3  D5:2 C5:1  B4:2 G4:1  A4:2 E4:1  A4:3'
    ch = {'Dm': 'D3 A3 D4 F4', 'C': 'C3 G3 C4 E4', 'Am': 'A2 E3 A3 C4', 'F': 'F2 C3 F3 A3', 'G': 'G2 D3 G3 B3'}
    ca = 'Dm C Dm Am F C Am Dm'.split(); cb = 'F C G Dm F C Am Dm'.split(); cc = 'Dm C F Am Dm G Am Am'.split()
    form = [('i', ['Dm']*4, None), ('a', ca, A), ('a2', ca, A2), ('b', cb, B), ('c', cc, C), ('a3', ca, A), ('b2', cb, B), ('a4', ca, A2)]
    t = {k: [] for k in ('lute', 'rec', 'harp', 'str', 'oboe', 'cello', 'drum', 'tamb', 'drone')}; bar = 0
    for name, chords, mel in form:
        at = bar*3
        if mel:
            for inst, up, v in {'a': [('lute', 0, 92)], 'a2': [('rec', 0, 78)], 'b': [('rec', 0, 82), ('lute', -12, 70)], 'c': [('oboe', 0, 74)], 'a3': [('oboe', 0, 76), ('lute', 0, 58)], 'b2': [('rec', 0, 84), ('oboe', -12, 62)], 'a4': [('rec', 0, 74), ('lute', 0, 66)]}[name]: t[inst] += seq(at, mel, v, up)
        for i, c in enumerate(chords):
            b = at+i*3; n = ch[c].split()
            if name != 'a': t['harp'] += [(b+j*.5, n[k], 1.2, 62-3*(j % 2)) for j, k in enumerate((0, 1, 2, 3, 2, 1))]
            else: t['harp'] += [(b, n[0], 2.5, 60), (b+1, n[2], 1, 48), (b+2, n[3], 1, 48)]
            if name in ('b', 'c', 'a3', 'b2', 'a4'): t['str'] += [(b, m, 3, 50 if name != 'b2' else 60) for m in n[1:]]
            if name in ('c', 'b2', 'a3', 'a4'): t['cello'] += [(b, n[0], 2.9, 60)]
            if name in ('a2', 'b', 'a3', 'b2', 'a4'): t['drum'] += [(b, 'D2', .5, 62), (b+1.5, 'D2', .5, 40), (b+2, 'D2', .5, 50)]
            if name in ('b', 'b2'): t['tamb'] += [(b+k, 54, .3, v) for k, v in ((0, 34), (1, 46), (2, 46))]
            if name in ('i', 'a', 'a2'): t['drone'] += [(b, 'D3', 3.05, 34), (b, 'A3', 3.05, 30)]
        bar += len(chords)
    bpm = 104; L = bar*3*60/bpm
    x = play([(24, 0, 100, 48, t['lute']), (74, 1, 84, 78, t['rec']), (46, 2, 92, 40, t['harp']), (48, 3, 70, 64, t['str']), (68, 4, 74, 84, t['oboe']), (42, 5, 78, 56, t['cello']), (116, 6, 62, 64, t['drum']), (0, 9, 60, 74, t['tamb']), (48, 7, 60, 64, t['drone'])], bpm, L+5)
    n = int(L*SR); y = x[:n].copy(); tail = x[n:]; y[:len(tail)] += tail; return y  # the last notes ring into the start of the loop
FX = {'click': click, 'denied': denied, 'place': place, 'hammer1': hammer(420), 'hammer2': hammer(470), 'hammer3': hammer(385), 'chop1': wood(300, 4500), 'chop2': wood(345, 5200), 'pick1': pick(1500), 'pick2': pick(1720), 'harvest': rustle, 'deposit': deposit,
      'sword1': sword(1180), 'sword2': sword(1350), 'sword3': sword(1010), 'club1': club(120), 'club2': club(95), 'arrow1': arrow(1.), 'arrow2': arrow(1.12), 'fire': fire, 'dark': dark, 'heal': heal, 'spell': spell,
      'enemy_die1': grunt(165, .38, 1.), 'enemy_die2': grunt(135, .45, 1.2), 'ally_die': grunt(120, .5, .4), 'roar': roar, 'crumble': crumble, 'level_up': level_up, 'build_done': build_done, 'upgrade_done': upgrade_done, 'train_ready': train_ready,
      'horn': horn, 'alarm': alarm, 'victory': victory, 'defeat': defeat, 'jingle': jingle, 'music': music}
# Peak level of each file: frequent sounds are quieter than rare ones.
PEAK = dict(click=.30, denied=.40, place=.65, harvest=.28, deposit=.28, horn=.75, alarm=.6, victory=.8, defeat=.75, jingle=.6, music=.6, crumble=.8, roar=.8, spell=.7, heal=.4, level_up=.6, build_done=.6, upgrade_done=.65, train_ready=.5)
if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    for n in sys.argv[2:] or FX:
        rng = np.random.default_rng(sum(map(ord, n))); x = np.asarray(FX[n]()); pk = PEAK.get(n, .5); x = x*pk/np.abs(x).max()
        if n != 'music': k = int(.02*SR); f = np.ones(len(x)); f[-k:] = np.linspace(1, 0, k); x = x*(f if x.ndim == 1 else f[:, None])
        w = f'{out}/{n}.wav'; wavfile.write(w, SR, (x*32767).astype(np.int16)); subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', w, '-c:a', 'libvorbis', '-q:a', '4' if n == 'music' else '3', f'{out}/{n}.ogg'], check=True); os.remove(w)
        print(f'{n:13s} {len(x)/SR:6.2f} s  rms {np.sqrt((x**2).mean()):.3f}  {os.path.getsize(f"{out}/{n}.ogg")//1024} KB')
