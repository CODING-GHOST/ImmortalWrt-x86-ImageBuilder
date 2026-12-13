// Injected into the pinned ImmortalWrt flash view before firmware validation.
const partitionInspect = rpc.declare({ object: 'router.upgrade', method: 'inspect' });
const partitionCancel = rpc.declare({ object: 'router.upgrade', method: 'cancel' });
const partitionAuthorize = rpc.declare({
    object: 'router.upgrade', method: 'authorize', params: [ 'key', 'confirm', 'password' ]
});

const managerStatus = rpc.declare({ object: 'partition.manager', method: 'status', reject: true });
const managerDocs = 'https://github.com/CODING-GHOST/luci-ccc/tree/main/luci-app-partition-manager#readme';

async function guardPartitions(github) {
    await partitionCancel();
    const plan = await partitionInspect();
    if (plan.tooLarge)
        throw new Error('镜像超过整块系统盘的可用容量，无法安装。请构建更小的固件。');
    if (!Number.isInteger(plan.loss))
        throw new Error('无法验证 EFI 镜像或系统盘 GPT。请检查磁盘、固件和权限，禁止强制写入。');
    if (!plan.loss)
        return;
    const installed = await managerStatus().then(s => !!s.phase).catch(() => false);
    const mib = sectors => +(sectors / 2048).toFixed(3) + ' MiB';
    const compare = (name, old, next) => E('tr', {class:'tr'}, [
        E('td', {class:'td'}, name), E('td', {class:'td'}, old), E('td', {class:'td'}, next)
    ]);
    return new Promise((resolve, reject) => {
        const password = E('input', { type: 'password', autocomplete: 'off', placeholder: 'root 密码' });
        const accept = E('input', { type: 'checkbox' });
        const message = E('p', { 'class': 'alert-message danger' }, '');
        const disable = value => { cancel.disabled = adjust.disabled = confirm.disabled = value; };
        const leave = async move => {
            disable(true);
            password.value = '';
            let destination;
            try {
                await fs.remove('/tmp/firmware.bin');
            } catch {
                reject(new Error('已取消升级，但临时镜像清理失败，请检查后重试。'));
                return;
            }
            if (move && installed) {
                destination = L.url('admin/system/partition-manager') + '#upgrade=' + plan.efi + ',' + plan.root;
                try {
                    const source = github && github.tag ? {tag:github.tag, repository:github.repository,
                        asset:github.asset, digest:github.sha256sum} : null;
                    sessionStorage.setItem('router.upgrade.plan', JSON.stringify({
                        efi:plan.efi, root:plan.root, github:source, created:Date.now()
                    }));
                } catch { /* The fragment still carries the requested sizes. */ }
            } else if (move) {
                destination = managerDocs;
            }
            reject(Object.assign(new Error('已取消升级'), {partitionExit:true, destination}));
        };
        const cancel = E('button', {type:'button', class:'btn', click:() => leave(false)}, '取消升级');
        const adjust = E('button', {type:'button', class:'btn cbi-button cbi-button-action important',
            click:() => leave(true)}, installed ? '前往分区调整（推荐）' : '前往 GitHub 获取分区插件（推荐）');
        const confirm = E('button', { 'class': 'btn cbi-button-negative', click: async () => {
            if (!accept.checked || !password.value) {
                message.textContent = '请勾选风险确认并输入 root 密码。';
                return;
            }
            disable(true);
            try {
                const request = partitionAuthorize(plan.key, true, password.value);
                password.value = '';
                if (!(await request).ok)
                    throw new Error();
                ui.showModal('正在验证固件', [ E('p', {}, '本次有损授权有效期为 3 分钟。') ]);
                resolve();
            } catch (error) {
                message.textContent = '验证失败，请检查 root 密码、固件和磁盘状态。';
                disable(false);
            } finally {
                password.value = '';
            }
        } }, '验证并继续有损安装');
        ui.showModal('系统分区扩容空间不足', [
            E('table', {class:'table'}, [
                compare('分区', '当前', '新固件'),
                compare('EFI', mib(plan.oldEfi), plan.efi + ' MiB'),
                compare('根分区', mib(plan.oldRoot), plan.root + ' MiB'),
                compare('系统后方连续空闲', mib(plan.free), '—')
            ]),
            E('p', {}, '新系统需要占用到扇区 ' + (plan.end - 1) + '，后续分区从扇区 ' + plan.limit +
                ' 开始。还需腾出 ' + Math.ceil((plan.end - plan.limit) / 2048) + ' MiB 连续空间。'),
            E('p', { 'class': 'alert-message danger' }, '有损安装会删除 ' + plan.loss +
                ' 个重叠分区的记录并覆盖数据，NAS 文件可能永久丢失。保留配置无法保护数据分区。'),
            E('p', {}, installed ? '请先独立备份。前往调整将取消本次刷写并预填分区大小，仍需预览和确认。' :
                '未检测到可用的分区管理插件。前往 GitHub 查看安装说明将取消本次刷写。'),
            E('div', {class:'right'}, [cancel, ' ', adjust]),
            E('hr'),
            E('p', {}, '仅在决定放弃重叠分区时使用有损安装，请通过 HTTPS 操作。'),
            E('label', {}, [ accept, ' 我确认放弃重叠分区及其数据' ]),
            E('p', {}, password), message, E('div', { 'class': 'right' }, [ confirm ])
        ]);
    });
}

// A fragment selects the staged image. Only an explicit button click consumes it.
const githubPrepare = rpc.declare({ object: 'github.sysupgrade', method: 'prepare', params: ['sha256'] });
async function prepareGithubImage(digest) {
    if (!/^[a-f0-9]{64}$/.test(digest))
        throw new Error('镜像摘要无效。');
    const result = await githubPrepare(digest);
    if (result.sha256sum !== digest || !Number.isInteger(result.size) || result.size <= 0)
        throw new Error(result.error || '无法读取校验结果，请返回检查更新页面。');
    return result;
}
