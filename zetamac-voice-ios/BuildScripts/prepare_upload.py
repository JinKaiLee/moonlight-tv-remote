from pathlib import Path
from hashlib import sha256
import base64,json,plistlib,re,zipfile

root=Path(__file__).resolve().parent.parent
excluded={'.git','.build','.derived','.swiftpm','dist','__pycache__','xcuserdata','VoiceModel'}
paths=[p for p in root.rglob('*') if p.is_file() and not any(part in excluded or part == '.env' or part.startswith('.env.') for part in p.relative_to(root).parts)]
for name in ['App/Info.plist','App/PrivacyInfo.xcprivacy']:
    plistlib.loads((root/name).read_bytes())
entries=[]
images=[]
for path in sorted(paths):
    relative=path.relative_to(root).as_posix()
    data=path.read_bytes()
    if re.search(rb'\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}\b|C:[/\\]Users[/\\]|BEGIN (?:RSA |EC )?PRIVATE KEY|192\.168\.',data):
        raise RuntimeError('Private host/device data in source: '+relative)
    if relative.endswith('.png'):
        if data[:8]!=b'\x89PNG\r\n\x1a\n': raise RuntimeError('Invalid app icon')
        images.append({'path':'zetamac-voice-ios/'+relative,'encoding':'base64','content':base64.b64encode(data).decode()})
    else:
        text=data.decode('utf-8').replace('\r\n','\n')
        public_path='zetamac-voice-ios/'+relative
        if relative=='BuildScripts/github-build.yml':
            public_path='.github/workflows/build-zetamac-voice.yml'
        entries.append({'path':public_path,'type':'blob','mode':'100644','content':text})
dist=root/'dist'
dist.mkdir(exist_ok=True)
(dist/'public-tree-entries.json').write_text(json.dumps(entries))
(dist/'public-image-blobs.json').write_text(json.dumps(images))
with zipfile.ZipFile(dist/'ZetamacVoice-Project.zip','w',zipfile.ZIP_DEFLATED) as z:
    for path in paths: z.write(path,path.relative_to(root).as_posix())
report={'source_files':len(paths),'text_files':len(entries),'private_data_check':'passed',
        'project_zip_sha256':sha256((dist/'ZetamacVoice-Project.zip').read_bytes()).hexdigest()}
(dist/'source-check.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
