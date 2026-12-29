'use strict'
// Contrats de nettoyage. Le client fait une demande, l'équipe négocie puis partage le travail.

{
  const ROLES = ['lookout', 'floor', 'vehicle', 'casings']
  let root, state, chosen, note, draft

  const isMine = c => c.mine
  const current = () => state.list.find(c => c.id === chosen) || state.list.find(isMine) || state.list[0]

  async function refresh() {
    const { result } = await call('state')
    if (!root?.isConnected || !result) return
    state = { ...result, street: state.street }
    render()
  }

  async function act(name, ...args) {
    root.querySelectorAll('#ct button').forEach(b => { b.disabled = true })
    const { result, error } = await call(name, ...args)
    if (!root?.isConnected) return
    note = result ? '' : error || '…'
    if (result && name !== 'route') draft.price = ''
    await refresh()
  }

  const progress = (c, client) => {
    const names = client ? ['deal_asked', 'deal_paid', 'deal_working'] : ['deal_asked', 'deal_paid', 'deal_team']
    const at = c.status === 'open' ? 0 : 1 + (client || c.team.length >= state.minTeam ? 1 : 0)
    return `<ol class="steps flow">${names.map((name, i) => `<li class="${i < at ? 'ok' : i === at ? 'on' : ''}"><i></i>${t(name)}</li>`).join('')}</ol>`
  }

  /** Prix proposé, et réponse possible */
  function deal(c, side) {
    const waiting = c.priceBy === side
    return `<div class="card"><h3>${t(waiting ? 'deal_yours' : 'deal_theirs')}</h3><div class="num price">${money(c.price)}</div>
      <p class="mut">${t(waiting ? 'deal_wait' : side === 'client' ? 'deal_lock' : 'deal_take')}</p>
      <div class="act">${waiting ? '' : `<button class="pri" data-accept>${t('deal_accept')}</button>`}
      <span class="offer"><input type="text" inputmode="numeric" maxlength="7" data-price aria-label="${t('deal_other')}" placeholder="${t('deal_other')}" value="${esc(draft.price)}"><button class="sec" data-propose>${t('deal_propose')}</button></span></div></div>`
  }

  function clientView() {
    const c = state.list[0]
    if (!c) {
      return `<div class="two"><form class="card"><h3 class="lead">${t('order_title')}</h3>
        <fieldset><legend>${t('order_place')}</legend><div class="seg">
          <label><input type="radio" name="at" value="here"${draft.waypoint ? '' : ' checked'}><span>${t('order_here', esc(state.street))}</span></label>
          <label><input type="radio" name="at" value="map"${draft.waypoint ? ' checked' : ''}><span>${t('order_map')}</span></label></div></fieldset>
        <label>${t('order_details')}<textarea maxlength="200" rows="4" placeholder="${t('order_hint')}">${esc(draft.details)}</textarea></label>
        <label>${t('order_price')}<input type="text" inputmode="numeric" maxlength="7" data-price value="${esc(draft.price)}"></label>
        <p class="mut">${t('order_range', money(state.minPrice))} ${money(state.maxPrice)}</p>
        <button class="pri">${t('order_send')}</button></form>
        <div class="card"><h3>${t('order_how')}</h3><ol class="how"><li>${t('order_how1')}</li><li>${t('order_how2')}</li><li>${t('order_how3')}</li></ol></div></div>`
    }
    return `<div class="card">${progress(c, true)}<h3 class="lead">${esc(c.street)}</h3><p class="mut">${esc(c.at)}</p><p class="words">${esc(c.details)}</p></div>
      ${c.status === 'open' ? deal(c, 'client') + `<div class="act"><button class="sec" data-do="cancel">${t('order_cancel')}</button></div>`
        : `<div class="card"><h3>${t('deal_blocked')}</h3><div class="num price">${money(c.price)}</div><p class="mut">${t('deal_blocked_text')}</p></div>`}`
  }

  function teamCard(c) {
    const me = c.team.find(p => p.me)
    const places = Array.from({ length: state.maxTeam }, (_, i) => c.team[i])
    return `<div class="card"><h3>${t('team')} ${c.team.length} / ${state.maxTeam}</h3>
      <ul class="crew">${places.map(p => p ? `<li class="${p.me ? 'me' : ''}"><b>${esc(p.name)}</b><span>${t('role_' + p.role)}</span></li>` : `<li class="free"><span>${t('team_free')}</span></li>`).join('')}</ul>
      ${me || c.team.length < state.maxTeam ? `<p class="mut">${t(me ? 'role_change' : 'role_pick')}</p><div class="roles">${ROLES.map(role => `<button class="sec" data-role="${role}"${me?.role === role ? ' aria-pressed="true"' : ''}>${t('role_' + role)}</button>`).join('')}</div>` : ''}</div>`
  }

  function cleanerView() {
    if (!state.list.length) return `<div class="card blank"><h3 class="lead">${t('jobs_none')}</h3><p class="mut">${t('jobs_none_text')}</p></div>`
    const c = current()
    const item = o => `<li><button data-pick="${o.id}"${o === c ? ' aria-current="true"' : ''}><span><b>${esc(o.street)}</b><span>${money(o.price)}</span></span><span class="chip${o.mine ? ' ok' : ''}">${t(o.mine ? 'job_mine' : o.status === 'open' ? 'job_open' : 'job_running')}</span></button></li>`
    const share = Math.floor(c.price / Math.max(state.minTeam, c.team.length))
    return `<div class="two jobs"><div class="card list"><h3>${t('jobs')}</h3><ul>${state.list.map(item).join('')}</ul></div>
      <div class="scroll"><div class="card">${progress(c, false)}<h3 class="lead">${esc(c.street)}</h3><p class="mut">${esc(c.at)}</p><p class="words">${esc(c.details)}</p>
        ${c.coords ? `<div class="act"><button class="sec" data-route>${t('job_route')}</button></div>` : ''}</div>
      ${c.status === 'open' ? deal(c, 'cleaner') : teamCard(c)}
      ${c.mine ? `<div class="card"><h3>${t('job_end')}</h3><p class="mut">${t(c.team.length < state.minTeam ? 'job_end_few' : 'job_end_text', c.team.length < state.minTeam ? state.minTeam : money(share))}</p>
        <div class="act"><button class="pri" data-do="finish"${c.team.length < state.minTeam ? ' disabled' : ''}>${t('job_finish')}</button><button class="sec" data-do="leave">${t('job_leave')}</button></div></div>` : ''}</div></div>`
  }

  function render() {
    const focus = document.activeElement?.matches('[data-price]') ? '[data-price]' : document.activeElement?.matches('textarea') ? 'textarea' : ''
    const at = focus && document.activeElement.selectionStart
    const scroll = $('.scroll', root)?.scrollTop || 0
    $('#ct', root).innerHTML = (state.side === 'client' ? clientView() : cleanerView()) + `<p class="note bad" role="alert">${esc(note)}</p>`
    if (focus && $(focus, root)) {
      $(focus, root).focus()
      $(focus, root).setSelectionRange(at, at)
    }
    if ($('.scroll', root)) $('.scroll', root).scrollTop = scroll
    bind()
  }

  function bind() {
    const c = current(), on = (selector, handler) => root.querySelectorAll(selector).forEach(b => { b.onclick = () => handler(b) })
    const price = () => Number(draft.price)
    const input = $('[data-price]', root)
    if (input) input.oninput = () => { draft.price = input.value = input.value.replace(/\D/g, '') }
    const words = $('textarea', root)
    if (words) words.oninput = () => { draft.details = words.value }
    root.querySelectorAll('[name=at]').forEach(r => { r.onchange = () => { draft.waypoint = r.value === 'map' } })
    const form = $('form', root)
    if (form) {
      form.onsubmit = event => {
        event.preventDefault()
        act('create', { waypoint: draft.waypoint, details: draft.details, price: price() })
      }
    }
    on('[data-pick]', b => {
      chosen = Number(b.dataset.pick)
      note = draft.price = ''
      render()
    })
    on('[data-accept]', () => act('accept', c.id, c.price))
    on('[data-propose]', () => act('propose', c.id, price()))
    on('[data-role]', b => act('join', c.id, b.dataset.role))
    on('[data-route]', () => act('route', c.coords))
    on('[data-do]', b => {
      // Quitter ou annuler demande un second clic.
      if (b.dataset.do !== 'finish' && !b.dataset.sure) {
        b.dataset.sure = '1'
        b.textContent = t('confirm')
        return
      }
      act(b.dataset.do, c.id)
    })
  }

  screens.contracts = {
    open(section, data) {
      root = section
      state = data
      chosen = null
      note = ''
      draft = { price: '', details: '', waypoint: false }
      root.className = 'monitor'
      root.innerHTML = `<div class="lab night"><header class="nav">${icon('spray')}<h2>${t(data.side === 'client' ? 'contracts_client' : 'contracts_team')}</h2><button class="sec out">${t('close')}</button></header><div id="ct"></div></div>`
      $('.out', root).onclick = quit
      render()
    },
    refresh,
    leave() { root = null }
  }
}
