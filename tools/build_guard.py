"""Stage the protected x86 upgrade overlay on the Ubuntu Actions runner."""
from pathlib import Path
import hashlib
import subprocess
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
REV = '4b4ebd805036409f37529d20c604cd795fa762b8'
VIEW = 'luci-static/resources/view/system/flash.js'
URL = f'https://raw.githubusercontent.com/immortalwrt/luci/{REV}/modules/luci-mod-system/htdocs/{VIEW}'
DIGEST = '232de4bfc81eb548574aa78cc67251cf91b91ae274d7b1e6476746a70daafc1c'


def patch(source):
    if hashlib.sha256(source).hexdigest() != DIGEST:
        raise ValueError('Unexpected LuCI flash view')
    js = source.decode()
    dialog = (ROOT/'tools/partition-dialog.js').read_text()
    for old, new in [
        ('handleSysupgrade(storage_size, has_rootfs_data, ev) {',
         'handleSysupgrade(storage_size, has_rootfs_data, ev, githubDigest) {'),
        ("return ui.uploadFile('/tmp/firmware.bin', ev.target.firstChild)",
         """let staged = false;
        return (githubDigest ? prepareGithubImage(githubDigest).then(result => {
            staged = true;
            return result;
        }) : ui.uploadFile('/tmp/firmware.bin', ev.target.firstChild))"""),
        ('o.onclick = L.bind(this.handleSysupgrade, this, storage_size, has_rootfs_data);',
         """o.onclick = ev => this.handleSysupgrade(storage_size, has_rootfs_data, ev);
            const match = window.location.hash.match(/^#github-([a-f0-9]{64})$/);
            if (match) {
                o = ss.option(form.Button, 'github_image', 'GitHub Release');
                o.inputstyle = 'action important';
                o.inputtitle = '检查已校验的 GitHub 镜像';
                o.onclick = ev => this.handleSysupgrade(storage_size, has_rootfs_data, ev, match[1]);
            }"""),
        ("ui.showModal(_('Flash image?'), body);\n\t\t\t}, this, ev.target))\n\t\t\t.catch(function(e) { ui.addNotification(null, E('p', e.message)) })",
         """ui.showModal(_('Flash image?'), body);
            }, this, ev.target))
            .catch(async function(e) {
                if (e.partitionExit) {
                    ui.hideModal();
                    if (e.destination) window.location.assign(e.destination);
                    return;
                }
                if (staged) {
                    await partitionCancel().catch(() => {});
                    await fs.remove('/tmp/firmware.bin').catch(() => {});
                }
                ui.hideModal();
                ui.addNotification(null, E('p', {}, [document.createTextNode(e.message)]));
            })"""),
        ("btn.firstChild.data = _('Flash image...');",
         "btn.firstChild.data = githubDigest ? '检查已校验的 GitHub 镜像' : _('Flash image...');"),
        ('const isReadonlyView', dialog + '\nconst isReadonlyView'),
        ("return callSystemValidateFirmwareImage('/tmp/firmware.bin')",
         "return guardPartitions(githubDigest ? reply : null).then(() => callSystemValidateFirmwareImage('/tmp/firmware.bin'))"),
        ("return fs.remove('/tmp/firmware.bin').finally(ui.hideModal);",
         "return partitionCancel().finally(() => fs.remove('/tmp/firmware.bin')).finally(ui.hideModal);"),
        ("ui.showModal(_('Flash image?'), body);",
         "if (!is_valid || is_too_big || res[2].code != 0) cntbtn.disabled = true;\n"
         "\t\t\t\tui.showModal(_('Flash image?'), body);"),
        ('is_forceable = res[1].forceable', 'is_forceable = false'),
    ]:
        if js.count(old) != 1:
            raise ValueError('Unexpected LuCI integration point')
        js = js.replace(old,new)
    return js


if __name__ == '__main__':
    target = ROOT/'files/www'/VIEW
    target.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(URL, timeout=30) as response:
        target.write_text(patch(response.read()))
    binary = ROOT/'files/usr/sbin/router-gpt'
    binary.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['gcc','-std=gnu11','-Wall','-Wextra','-Werror','-O2','-static','-s',
                    str(ROOT/'tools/router-gpt.c'),'-o',str(binary),'-lz','-lcrypto','-ldl','-pthread'],check=True)
