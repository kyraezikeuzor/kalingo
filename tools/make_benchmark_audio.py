"""Builds the audio for the pronunciation benchmark in tools/CoreTests. Needs macOS voices and ffmpeg.

Everything is synthetic: Italian, Finnish, Portuguese and Spanish computer voices reading Igbo
text, plus altered copies of the lesson recordings. It contains no human learners, so its
results cannot say how well the matcher works for real people.

    python3 tools/make_benchmark_audio.py bench
"""
import json,subprocess,os,unicodedata,sys,concurrent.futures as cf
R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','Kalingo.swiftpm','Resources','Igbo','')
d=json.load(open(R+'offline_lessons.json')); B=os.path.join(sys.argv[1] if len(sys.argv)>1 else 'bench','')
for sub in ('ref','voice','var'): os.makedirs(B+sub,exist_ok=True)
def ff(*a): subprocess.run(['ffmpeg','-v','error','-y',*a],check=True)
def plain(s): return ''.join(c for c in unicodedata.normalize('NFD',s) if not unicodedata.combining(c))
V={'alice':'Alice','eddyit':'Eddy (Italian (Italy))','flofi':'Flo (Finnish (Finland))','luciana':'Luciana','monica':'Mónica','rockoes':'Rocko (Spanish (Spain))'}
F=16000
VAR={'slow':'atempo=0.75','fast':'atempo=1.3',
 'low':f'asetrate={F}*0.8,aresample={F},atempo=1.25','high':f'asetrate={F}*1.25,aresample={F},atempo=0.8'}
jobs=[]
def ref(i,r): ff('-i',R+r['storage_key'],'-ar','16000','-ac','1',f'{B}ref/{i:02d}.wav')
def voice(i,r,k,v):
    t=f'{B}voice/{k}_{i:02d}.aiff'; subprocess.run(['say','-v',v,'-o',t,plain(r['igbo'])],check=True)
    ff('-i',t,'-ar','16000','-ac','1',f'{B}voice/{k}_{i:02d}.wav'); os.remove(t)
def var(i,k,f): ff('-i',f'{B}ref/{i:02d}.wav','-af',f,'-ar','16000',f'{B}var/{k}_{i:02d}.wav')
def noise(i,snr):
    ff('-i',f'{B}ref/{i:02d}.wav','-f','lavfi','-i',f'anoisesrc=c=pink:r=16000:a={snr}:seed={i}','-filter_complex','[0]loudnorm=I=-20,aresample=16000[a];[a][1]amix=inputs=2:duration=first:normalize=0','-ar','16000',f'{B}var/noise_{i:02d}.wav')
with cf.ThreadPoolExecutor(8) as ex:
    list(ex.map(lambda x:ref(*x),enumerate(d)))
    fs=[ex.submit(voice,i,r,k,v) for i,r in enumerate(d) for k,v in V.items()]
    fs+=[ex.submit(var,i,k,f) for i in range(len(d)) for k,f in VAR.items()]+[ex.submit(noise,i,0.06) for i in range(len(d))]
    for f in fs: f.result()
ff('-f','lavfi','-i','anullsrc=r=16000:cl=mono','-t','2.5',f'{B}var/silence_00.wav')
for i in range(20):
    ff('-f','lavfi','-i',f'anoisesrc=c=pink:r=16000:a={0.02+0.02*i}:seed={i}','-t','2.5',f'{B}var/noiseonly_{i:02d}.wav')
json.dump([dict(i=i,igbo=r['igbo'],english=r['english'],key=r['storage_key']) for i,r in enumerate(d)],open(B+'index.json','w'))
