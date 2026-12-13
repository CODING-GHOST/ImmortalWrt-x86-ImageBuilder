// Browser-free exercise of the injected LuCI dialog and RPC calls.
const assert = require('node:assert/strict');
const vm = require('node:vm');
const source = require('node:fs').readFileSync('tools/partition-dialog.js','utf8');
let plan, fields, calls = 0, modal;
const methods = {
    prepare: async digest => ({size: 123, sha256sum: digest === 'a'.repeat(64) ? digest : ''}),
    cancel: async () => ({}),
    inspect: async () => plan,
    authorize: async (key, confirm, password) => {
        calls++;
        assert.equal(key, plan.key);
        return {ok: confirm && password === 'mock'};
    }
};
const ctx = vm.createContext({
    rpc: {declare: spec => methods[spec.method]},
    fs: {remove: async () => {}},
    ui: {showModal: title => modal = title, hideModal: () => modal = null},
    E: (tag, opts, label) => {
        const el = {...opts, label};
        if (tag === 'button' || tag === 'input') fields.push(el);
        return el;
    }
});
vm.runInContext(source,ctx);
async function run() {
    await assert.rejects(ctx.prepareGithubImage('bad'));
    await assert.rejects(ctx.prepareGithubImage('b'.repeat(64)));
    assert.equal((await ctx.prepareGithubImage('a'.repeat(64))).size, 123);
    plan = {loss:0};
    await ctx.guardPartitions();
    assert.equal(modal,undefined);
    plan = {ok:false};
    await assert.rejects(ctx.guardPartitions());
    plan = {loss:1,key:'sample',limit:4261888,end:8651264};
    for (const cancel of [true,false]) {
        fields = [];
        const decision = ctx.guardPartitions();
        await new Promise(resolve => setImmediate(resolve));
        const [password, accept, back, proceed] = fields;
        if (cancel) {
            await back.click();
            await assert.rejects(decision);
            continue;
        }
        password.value = 'mock';
        await proceed.click();
        assert.equal(calls,0);
        accept.checked = true;
        password.value = 'invalid';
        await proceed.click();
        assert.equal(password.value,'');
        assert.equal(proceed.disabled,false);
        password.value = 'mock';
        await proceed.click();
        await decision;
        assert.equal(calls,2);
        assert.equal(password.value,'');
    }
}
run().catch(err => {console.error(err); process.exitCode=1;});
