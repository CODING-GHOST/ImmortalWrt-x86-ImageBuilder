// Injected into the pinned ImmortalWrt flash view before firmware validation.
const partitionInspect = rpc.declare({ object: 'router.upgrade', method: 'inspect' });
const partitionCancel = rpc.declare({ object: 'router.upgrade', method: 'cancel' });
const partitionAuthorize = rpc.declare({
    object: 'router.upgrade', method: 'authorize', params: [ 'key', 'confirm', 'password' ]
});

async function guardPartitions() {
    await partitionCancel();
    const plan = await partitionInspect();
    if (plan.tooLarge)
        throw new Error('镜像超过整块系统盘的可用容量，无法安装。请构建更小的固件。');
    if (!Number.isInteger(plan.loss))
        throw new Error('无法验证 EFI 镜像或系统盘 GPT。请检查磁盘、固件和权限，禁止强制写入。');
    if (!plan.loss)
        return;
    return new Promise((resolve, reject) => {
        const password = E('input', { type: 'password', autocomplete: 'off', placeholder: 'root 密码' });
        const accept = E('input', { type: 'checkbox' });
        const message = E('p', { 'class': 'alert-message danger' }, '');
        const cancel = E('button', { 'class': 'btn cbi-button-action', click: async () => {
            password.value = '';
            ui.hideModal();
            await fs.remove('/tmp/firmware.bin').catch(() => {});
            reject(new Error('已取消，请调整数据分区起点后重新上传。'));
        } }, '取消，先调整分区');
        const confirm = E('button', { 'class': 'btn cbi-button-negative', click: async () => {
            if (!accept.checked || !password.value) {
                message.textContent = '请勾选风险确认并输入 root 密码。';
                return;
            }
            cancel.disabled = confirm.disabled = true;
            try {
                const request = partitionAuthorize(plan.key, true, password.value);
                password.value = '';
                if (!(await request).ok)
                    throw new Error();
                ui.showModal('正在验证固件', [ E('p', {}, '本次有损授权有效期为 3 分钟。') ]);
                resolve();
            } catch (error) {
                message.textContent = '验证失败，请检查 root 密码、固件和磁盘状态。';
                cancel.disabled = confirm.disabled = false;
            } finally {
                password.value = '';
            }
        } }, '验证并继续有损安装');
        ui.showModal('系统分区扩容空间不足', [
            E('p', {}, '新系统需要占用到扇区 ' + (plan.end - 1) + '，后续分区从扇区 ' + plan.limit +
                ' 开始。还需腾出 ' + Math.ceil((plan.end - plan.limit) / 2048) + ' MiB 连续空间。'),
            E('p', { 'class': 'alert-message danger' }, '有损安装会删除 ' + plan.loss +
                ' 个重叠分区的记录并覆盖数据，NAS 文件可能永久丢失。保留配置无法保护数据分区。'),
            E('p', {}, '建议取消，先备份并移动数据分区。若已决定放弃重叠分区，请通过 HTTPS 操作。'),
            E('label', {}, [ accept, ' 我确认放弃重叠分区及其数据' ]),
            E('p', {}, password), message, E('div', { 'class': 'right' }, [ cancel, ' ', confirm ])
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
