'use strict';
'require view';
'require fs';
'require ui';
'require dom';

const packageManager = '/usr/libexec/package-manager-call';
const packageName = /^[A-Za-z0-9][A-Za-z0-9+_.-]*$/;

async function listInstalled() {
	const packages = await fs.exec_direct(packageManager, ['list-installed'], 'json');

	if (!Array.isArray(packages))
		throw new Error('软件包管理器返回的数据格式无效。');

	return packages.filter(pkg => pkg && typeof pkg.name === 'string' && packageName.test(pkg.name))
		.sort((a, b) => a.name.localeCompare(b.name));
}

return view.extend({
	load: listInstalled,

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	render(packages) {
		let installed = packages;
		let needsReload = false;
		const selected = new Set();
		const readOnly = !L.hasViewPermission();
		const filter = E('input', {
			'type': 'search',
			'aria-label': '筛选已安装软件包',
			'placeholder': '按包名或描述筛选',
			'input': redraw
		});
		const count = E('span', { 'aria-live': 'polite' });
		const rows = E('tbody');
		const removeButton = E('button', {
			'type': 'button',
			'class': 'btn cbi-button-negative',
			'click': confirmRemove
		}, ['卸载所选软件包']);

		function updateSelection() {
			count.textContent = '已选 ' + selected.size + ' 个软件包';
			removeButton.disabled = readOnly || needsReload || selected.size === 0;
		}

		function redraw() {
			const query = filter.value.trim().toLowerCase();
			const visible = installed.filter(pkg =>
				pkg.name.toLowerCase().includes(query) ||
				String(pkg.description || '').toLowerCase().includes(query));

			dom.content(rows, visible.length ? visible.map(pkg => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [
					E('input', {
						'type': 'checkbox',
						'aria-label': '选择 ' + pkg.name,
						'checked': selected.has(pkg.name) || null,
						'disabled': readOnly || needsReload || null,
						'change': ev => {
							if (ev.target.checked)
								selected.add(pkg.name);
							else
								selected.delete(pkg.name);
							updateSelection();
						}
					})
				]),
				E('td', { 'class': 'td' }, [pkg.name]),
				E('td', { 'class': 'td' }, [String(pkg.version || '')]),
				E('td', { 'class': 'td' }, [String(pkg.description || '')])
			])) : [E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'colspan': 4 }, ['没有匹配的软件包。'])
			])]);
			updateSelection();
		}

		function confirmRemove() {
			if (removeButton.disabled)
				return;

			const names = Array.from(selected).sort();
			ui.showModal('确认卸载', [
				E('p', {}, ['将由 APK 软件包管理器处理以下软件包和依赖关系。']),
				E('ul', {}, names.map(name => E('li', {}, [name]))),
				E('div', { 'class': 'right' }, [
					E('button', { 'type': 'button', 'class': 'btn', 'click': ui.hideModal }, ['取消']),
					' ',
					E('button', {
						'type': 'button',
						'class': 'btn cbi-button-negative',
						'click': () => removePackages(names)
					}, ['确认卸载'])
				])
			]);
		}

		async function removePackages(names) {
			ui.showModal('正在卸载', [E('p', { 'class': 'spinning' }, ['正在等待软件包管理器完成操作。'])]);
			const messages = [];
			try {
				const result = await fs.exec_direct(packageManager, ['remove', ...names], 'json');
				messages.push(E('p', {}, [result.code === 0 ? 'APK 已处理卸载请求。' : 'APK 卸载失败。']));
				if (result.stdout)
					messages.push(E('pre', {}, [String(result.stdout)]));
				if (result.stderr)
					messages.push(E('pre', {}, [String(result.stderr)]));
			} catch (error) {
				messages.push(E('p', {}, ['无法获取卸载结果：' + error.message]));
			}

			try {
				installed = await listInstalled();
				const remaining = new Set(installed.map(pkg => pkg.name));
				const kept = names.filter(name => remaining.has(name));
				if (kept.length)
					messages.push(E('p', {}, ['仍然安装：' + kept.join('、')]));
				selected.clear();
				redraw();
			} catch (error) {
				needsReload = true;
				selected.clear();
				redraw();
				messages.push(E('p', {}, ['无法刷新软件包列表，请重新加载页面：' + error.message]));
			}
			if (ui.menu && ui.menu.flushCache)
				ui.menu.flushCache();

			messages.push(E('div', { 'class': 'right' }, [
				E('button', { 'type': 'button', 'class': 'btn', 'click': ui.hideModal }, ['关闭'])
			]));
			ui.showModal('卸载结果', messages);
		}

		redraw();
		return E('div', {}, [
			E('h2', {}, ['高级卸载']),
			E('div', { 'class': 'cbi-section' }, [
				filter, ' ', removeButton, ' ', count
			]),
			E('table', { 'class': 'table' }, [
				E('thead', {}, [E('tr', { 'class': 'tr cbi-section-table-titles' },
					['选择', '软件包', '版本', '描述'].map(title => E('th', { 'class': 'th' }, [title])))]),
				rows
			])
		]);
	}
});
