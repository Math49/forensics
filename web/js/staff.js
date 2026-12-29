'use strict'
// Tableau de bord du staff : équilibrage, comptes rendus du SAMD et journal.

{
  const TABS = [['balance', 'gauge'], ['records', 'report'], ['journal', 'list']]
  const FILTERS = ['all', 'scene', 'lab', 'samd', 'registry', 'cleaner', 'staff']
  const PERIODS = [7, 14, 30]

  let root, state, tab, days, lists, open, filter, search, turn = 0

  const box = () => $('#st', root)
  const shown = (item, value) => value == null ? '–' : item.key === 'work' ? t('minutes', value.toFixed(value < 10 ? 1 : 0).replace('.', ',')) : Math.round(value) + ' %'
  const target = item => item.key === 'work' ? t('target_under', item.max) : t('target_range', item.min).replace('%2', item.max)

  /* ---------- cadre ---------- */

  function frame() {
    root.innerHTML = `<div class="lab staff"><nav class="side"><h2>${icon('badge')}<span>${t('staff')}</span></h2>
      ${TABS.map(([key, pic]) => `<button data-tab="${key}" aria-label="${t('staff_' + key)}">${icon(pic)}<span>${t('staff_' + key)}</span></button>`).join('')}
      <button class="leave" data-tab="leave" aria-label="${t('close')}">${icon('leave')}<span>${t('close')}</span></button></nav>
      <div id="st" class="scroll"></div></div>`
    root.querySelectorAll('[data-tab]').forEach(b => { b.onclick = () => b.dataset.tab === 'leave' ? quit() : go(b.dataset.tab) })
  }

  function go(name) {
    tab = name
    open = null
    root.querySelectorAll('[data-tab]').forEach(b => b.dataset.tab === tab ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'))
    box().scrollTop = 0
    if (tab === 'balance') return balance()
    if (tab === 'journal') journalFrame()
    else box().innerHTML = `<h2 class="page">${t('staff_records')}</h2><p class="mut">${t('records_text')}</p><div class="card rows" id="rows"></div>`
    load()
  }

  const fail = error => `<p class="note bad" role="alert">${esc(error || '…')}</p>`

  /* ---------- équilibrage ---------- */

  function gauge(item) {
    const top = item.key === 'work' ? item.max * 2 : 100
    const at = value => Math.max(0, Math.min(100, value / top * 100))
    return `<div class="range" aria-hidden="true"><i style="left:${at(item.min)}%;width:${at(item.max) - at(item.min)}%"></i>${item.value == null ? '' : `<b style="left:${at(item.value)}%"></b>`}</div>`
  }

  function row(item) {
    const advice = item.status === 'low' || item.status === 'high' ? t(`advice_${item.key}_${item.status}`) : ''
    const change = item.before == null || item.value == null ? '' : `<span>${t('before', shown(item, item.before))}</span>`
    const wait = item.waiting ? `<span>${t('waiting', item.waiting)}</span>` : ''
    return `<li class="card ind ${item.status}"><div class="what"><h3>${t('ind_' + item.key)}</h3><p class="mut">${t('ind_' + item.key + '_text')}</p></div>
      <b class="num">${shown(item, item.value)}</b>
      <div class="how-far">${gauge(item)}<p class="mut"><span>${target(item)}</span><span>${t(item.key === 'work' ? 'count_scenes' : 'count_of', item.count).replace('%2', item.total)}</span>${change}${wait}</p></div>
      <span class="chip${item.status === 'ok' ? ' ok' : item.status === 'few' ? ' few' : ''}">${t('state_' + item.status)}</span>
      ${advice ? `<p class="advice">${advice}</p>` : ''}</li>`
  }

  function balance() {
    const good = state.list.filter(i => i.status === 'ok').length, live = state.live
    const measured = Math.floor(state.measured)
    const facts = [['live_traces', `${live.ground} / ${live.maxGround}`], ['live_prints', live.prints], ['live_dna', `${live.dna} / ${live.capacity}`], ['live_contracts', live.contracts],
      ...live.stock.map(s => ['live_' + s.item, `${s.left} / ${s.weekly}`])]
    box().innerHTML = `<div class="top"><div><h2 class="page">${t('good_count', good).replace('%2', state.list.length)}</h2>
        <p class="mut">${t('since', esc(state.since))} ${t(measured < 1 ? 'measured_today' : measured === 1 ? 'measured_one' : 'measured', measured)}</p></div>
        <div class="seg3" role="group" aria-label="${t('period')}">${PERIODS.map(d => `<button data-days="${d}" aria-pressed="${d === state.days}">${t('days_n', d)}</button>`).join('')}</div></div>
      <ul class="inds">${state.list.map(row).join('')}</ul>
      <dl class="card now">${facts.map(([key, value]) => `<div><dt>${t(key)}</dt><dd>${esc(value)}</dd></div>`).join('')}</dl>
      <div class="card again"><div><h3>${t('reset_title')}</h3><p class="mut">${t('reset_text')}</p></div><button class="sec" data-reset>${t('reset')}</button></div><div id="err"></div>`
    root.querySelectorAll('[data-days]').forEach(b => { b.onclick = () => update('state', Number(b.dataset.days)) })
    $('[data-reset]', root).onclick = ({ currentTarget: b }) => {
      if (b.dataset.sure) return update('reset', state.days)
      b.dataset.sure = '1'
      b.textContent = t('confirm')
    }
  }

  async function update(name, value) {
    const mine = ++turn
    const { result, error } = await call(name, value)
    if (!root?.isConnected || mine !== turn || tab !== 'balance') return
    if (!result) return void ($('#err', root).innerHTML = fail(error))
    state = result
    balance()
  }

  /* ---------- listes ---------- */

  /** Charge la première page, ou la suite */
  async function load(more) {
    const mine = ++turn, name = tab
    const last = more ? lists.at(-1).id : undefined
    const { result, error } = name === 'journal' ? await call('journal', filter, search, last) : await call('reports', last)
    if (!root?.isConnected || mine !== turn || tab !== name) return
    if (!result) return void ($('#rows', root).innerHTML = fail(error))
    lists = more ? lists.concat(result.rows) : result.rows
    const line = name === 'journal' ? entry : record
    $('#rows', root).innerHTML = lists.length
      ? `<ul>${lists.map(line).join('')}</ul>${result.more ? `<button class="sec" data-more>${t('more')}</button>` : ''}`
      : `<p class="mut none">${t(name === 'journal' ? 'journal_none' : 'records_none')}</p>`
    const next = $('[data-more]', root)
    if (next) next.onclick = () => { next.disabled = true; load(true) }
    root.querySelectorAll('[data-open]').forEach(b => { b.onclick = () => show(Number(b.dataset.open)) })
  }

  const record = r => `<li><button data-open="${r.id}"><span><b>${esc(r.medic)}</b><span>${esc(r.at)}</span></span><span>${esc(r.number || t('not_printed'))}</span><span>${t('listed', r.listed)}</span>
    ${r.removed ? `<span class="chip">${t('removed', r.removed)}</span>` : '<span></span>'}</button></li>`

  async function show(id) {
    const mine = ++turn
    const { result: r, error } = await call('report', id)
    if (!root?.isConnected || mine !== turn) return
    if (!r) return void ($('#rows', root).innerHTML = fail(error))
    box().scrollTop = 0
    box().innerHTML = `<button class="sec back">${t('back')}</button><h2 class="page">${esc(r.number || t('not_printed'))}</h2>
      <dl class="card now">${[['rec_medic', r.medic], ['rec_at', r.at], ['rec_code', r.code], ['rec_analysis', r.analysis], ['rec_officer', r.officer]].map(([k, v]) => `<div><dt>${t(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>
      ${r.people.length ? `<ul class="faces">${r.people.map(p => `<li class="card${p.removed ? ' cut' : ''}">${p.photo ? `<img src="${esc(p.photo)}" alt="">` : '<i></i>'}<div><b>${esc(p.name)}</b><span>${p.percent} %</span></div>${p.removed ? `<span class="chip">${t('cut')}</span>` : ''}</li>`).join('')}</ul>`
        : `<p class="card mut">${t(r.reason === 'too_many_matches' ? 'rec_too_many' : 'rec_nobody')}</p>`}`
    $('.back', root).onclick = () => go('records')
  }

  /* ---------- journal ---------- */

  function journalFrame() {
    box().innerHTML = `<h2 class="page">${t('staff_journal')}</h2><form class="look"><input type="text" maxlength="40" value="${esc(search)}" placeholder="${t('journal_hint')}" aria-label="${t('journal_hint')}" autocomplete="off" spellcheck="false"><button class="pri">${t('search')}</button></form>
      <div class="seg3 wide" role="group" aria-label="${t('filter')}">${FILTERS.map(f => `<button data-filter="${f}" aria-pressed="${f === filter}">${t('filter_' + f)}</button>`).join('')}</div>
      <div class="card rows log" id="rows"></div>`
    $('form', root).onsubmit = event => {
      event.preventDefault()
      search = $('input', root).value
      load()
    }
    root.querySelectorAll('[data-filter]').forEach(b => {
      b.onclick = () => {
        filter = b.dataset.filter
        root.querySelectorAll('[data-filter]').forEach(x => x.setAttribute('aria-pressed', x === b))
        load()
      }
    })
  }

  function detail([key, value]) {
    if (value == null || Array.isArray(value) && !value.length) return ''
    if (value === true || value === false) value = t(value ? 'yes' : 'no')
    else if (key === 'score') value = Math.round(value * 100) + ' %'
    else if (key === 'price') value = money(value)
    else if (Array.isArray(value)) value = value.join(', ')
    else if (['product', 'item', 'kind'].includes(key)) value = texts['val_' + value] ?? value
    return `<span>${esc(texts['dat_' + key] ?? key)} : ${esc(value)}</span>`
  }

  const entry = r => `<li><span class="mut">${esc(r.at)}</span><div><b>${esc(texts['act_' + r.action] ?? r.action)}</b><p>${esc(r.actor || t('server'))}${r.target ? ` <span class="mut">${esc(r.target)}</span>` : ''}</p>
    ${r.data ? `<p class="mut data">${Object.entries(r.data).map(detail).join('')}</p>` : ''}</div></li>`

  screens.staff = {
    open(section, data) {
      root = section
      state = data
      lists = []
      filter = 'all'
      search = ''
      root.className = 'monitor'
      frame()
      go('balance')
    },
    leave() { root = null }
  }
}
