"""Run real PowerShell/Git against disposable source trees; never install an APK."""
import json
import hashlib
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SHELL=shutil.which('pwsh') or shutil.which('powershell')
TOOLS=Path(__file__).resolve().parent


@unittest.skipUnless(SHELL and shutil.which('git'),'PowerShell and Git required')
class PreviewIdentityTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory(prefix='momiq preview test ');self.addCleanup(temp.cleanup)
        self.root=Path(temp.name)
        for folder in ('tool','lib/core/config','assets','config','.local'):(self.root/folder).mkdir(parents=True,exist_ok=True)
        for name in ('source-identity.ps1','build-preview.ps1'):shutil.copyfile(TOOLS/name,self.root/'tool'/name)
        (self.root/'lib/main.dart').write_text('TEST a')
        (self.root/'config/local.json').write_text('{"MOMIQ_ENV":"local","MOMIQ_API_URL":"http://127.0.0.1:8081/api"}')
        (self.root/'.gitignore').write_text('.local/\nbuild/\nlib/core/config/maps_key.local.dart\n')
        self.git('init','-q');self.git('add','.')
        self.git('-c','user.name=TEST','-c','user.email=test@example.invalid','commit','-qm','TEST fixture')

    def git(self,*args):
        return subprocess.check_output(['git','-C',str(self.root),*args],text=True,stderr=subprocess.DEVNULL).strip()

    def run_ps(self,code,success=True):
        runner=self.root/'.local/run.ps1'
        runner.write_text("$ErrorActionPreference='Stop'\n$root=Split-Path $PSScriptRoot -Parent\n. (Join-Path $root 'tool/source-identity.ps1')\n"+code,encoding='utf-8')
        result=subprocess.run([SHELL,'-NoProfile','-File',str(runner)],capture_output=True,text=True,timeout=40)
        if success:self.assertEqual(result.returncode,0,result.stderr)
        else:self.assertNotEqual(result.returncode,0)
        return result

    def identity(self):
        return json.loads(self.run_ps('Get-MomiqSourceIdentity -Root $root | ConvertTo-Json -Compress').stdout)

    def test_committed_identity_tracks_actual_changes_but_ignores_build_output(self):
        first=self.identity()
        (self.root/'build').mkdir();(self.root/'build/old.apk').write_bytes(b'TEST')
        (self.root/'.local/log.txt').write_text('TEST')
        self.assertEqual(first,self.identity())
        (self.root/'lib/main.dart').write_text('TEST b')
        changed=self.identity()
        self.assertEqual(first['sourceCommit'],changed['sourceCommit'])
        self.assertNotEqual(first['sourceTreeSha256'],changed['sourceTreeSha256'])

    def test_untracked_source_ignored_override_and_deletion_change_digest(self):
        previous=self.identity()['sourceTreeSha256']
        for path,data in [('lib/new.dart','new'),('lib/core/config/maps_key.local.dart','TEST override'),('assets/new.txt','asset')]:
            (self.root/path).write_text(data)
            current=self.identity()['sourceTreeSha256'];self.assertNotEqual(previous,current);previous=current
        (self.root/'lib/main.dart').unlink()
        self.assertNotEqual(previous,self.identity()['sourceTreeSha256'])

    def test_old_or_stale_manifest_refuses_installation(self):
        identity=self.identity()
        manifest=self.root/'.local/manifest.json'
        for value in ({},{'schemaVersion':2,**identity}):
            manifest.write_text(json.dumps(value))
            result=self.run_ps("$m=Get-Content (Join-Path $root '.local/manifest.json') -Raw | ConvertFrom-Json\nAssert-MomiqPreviewSource -Root $root -Manifest $m",success=bool(value))
        (self.root/'lib/main.dart').write_text('changed')
        self.run_ps("$m=Get-Content (Join-Path $root '.local/manifest.json') -Raw | ConvertFrom-Json\nAssert-MomiqPreviewSource -Root $root -Manifest $m",success=False)

    def test_source_mutation_during_successful_build_keeps_previous_evidence(self):
        # Replace only Flutter and the read-only health transport in this fixture.
        (self.root/'tool/flutter.ps1').write_text("Set-Content (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib/main.dart') 'changed during build'\n$global:LASTEXITCODE=0\n")
        manifest=self.root/'.local/preview-apk.json';manifest.write_text('OLD TEST evidence')
        self.run_ps("function Invoke-RestMethod { return @{mode='local';instanceId='TEST'} }\n& (Join-Path $root 'tool/build-preview.ps1')",success=False)
        self.assertEqual(manifest.read_text(),'OLD TEST evidence')

    def fake_build(self,extra=''):
        (self.root/'tool/flutter.ps1').write_text("$r=Split-Path $PSScriptRoot -Parent\n"
            "$dir=Join-Path $r 'build/app/outputs/flutter-apk'\n"
            "New-Item -ItemType Directory -Force $dir | Out-Null\n"
            "[IO.File]::WriteAllBytes((Join-Path $dir 'app-debug.apk'),[Text.Encoding]::UTF8.GetBytes('TEST fake APK'))\n"
            +extra+"\n$global:LASTEXITCODE=0\n")

    def test_successful_build_records_matching_source_config_and_binary(self):
        self.fake_build()
        before=self.identity()
        self.run_ps("function Invoke-RestMethod { return @{mode='local';instanceId='TEST'} }\n& (Join-Path $root 'tool/build-preview.ps1')")
        manifest=json.loads((self.root/'.local/preview-apk.json').read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['schemaVersion'],2)
        self.assertEqual(manifest['sourceCommit'],before['sourceCommit'])
        self.assertEqual(manifest['sourceTreeSha256'],before['sourceTreeSha256'])
        self.assertEqual(manifest['sha256'].lower(),hashlib.sha256(b'TEST fake APK').hexdigest())
        self.assertEqual(manifest['configSha256'].lower(),hashlib.sha256((self.root/'.local/preview-build-config.json').read_bytes()).hexdigest())

    def test_config_mutation_and_failed_build_do_not_replace_old_manifest(self):
        manifest=self.root/'.local/preview-apk.json'
        for failure in ('config','exit'):
            with self.subTest(failure=failure):
                manifest.write_text('OLD TEST evidence')
                if failure=='config':self.fake_build("Set-Content (Join-Path $r '.local/preview-build-config.json') '{}' ")
                else:(self.root/'tool/flutter.ps1').write_text('exit 7\n')
                self.run_ps("function Invoke-RestMethod { return @{mode='local';instanceId='TEST'} }\n& (Join-Path $root 'tool/build-preview.ps1')",success=False)
                self.assertEqual(manifest.read_text(),'OLD TEST evidence')
