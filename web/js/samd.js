'use strict'
// Terminal du SAMD : code tapé à la main, recherche, compte rendu, tubes à enregistrer.

{
  let root, state, work, timer, helixLit = 0, watcher
  const EMPTY = '__________'
  const fresh = () => ({ phase: 'code', code: '', markers: EMPTY, people: [], out: new Set(), seen: false })

  const body = () => $('#wd', root)
  const clean = text => text.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6)

  /* ---------- décor ---------- */

  function aurora(canvas) {
    const w = canvas.width = Math.max(1, canvas.clientWidth), h = canvas.height = Math.max(1, canvas.clientHeight)
    const c = canvas.getContext('2d'), next = random(12)
    let fill = c.createLinearGradient(0, 0, w, h)
    fill.addColorStop(0, '#04151d')
    fill.addColorStop(.55, '#0d1330')
    fill.addColorStop(1, '#22123a')
    c.fillStyle = fill
    c.fillRect(0, 0, w, h)
    for (let i = 0; i < 170; i++) {
      c.fillStyle = `rgba(255,255,255,${next() * .7})`
      c.fillRect(next() * w, next() * h * .8, 1 + next(), 1 + next())
    }
    for (let x = 0; x < w; x += 2) {
      const u = x / w, top = h * (.16 + .1 * Math.sin(u * 5 + 1) + .05 * Math.sin(u * 13))
      const length = h * (.5 + .16 * Math.sin(u * 9) + .07 * Math.sin(u * 41))
      const light = Math.max(.05, .2 + .14 * Math.sin(u * 23) + .09 * Math.sin(u * 67))
      const mix = Math.max(0, Math.min(1, (u - .35) * 2)), color = mix < .5 ? '48,240,150' : '206,92,240'
      fill = c.createLinearGradient(0, top, 0, top + length)
      fill.addColorStop(0, `rgba(${color},0)`)
      fill.addColorStop(.7, `rgba(${color},${light * (mix < .5 ? 1 - mix * .9 : .35 + mix * .5)})`)
      fill.addColorStop(1, `rgba(${color},0)`)
      c.fillStyle = fill
      c.fillRect(x, top, 2, length)
    }
  }

  /** Hélice : les barreaux lus s'allument un à un. */
  function helix(canvas) {
    helixLit = 0
    stage(canvas, (c, w, h, time) => {
      const turn = time * (work.phase === 'search' ? 2.6 : .7), wide = w > h * 1.3
      const length = wide ? w : h, reach = (wide ? h : w) * (wide ? .3 : .27), size = wide ? .6 : .95
      const put = (along, side) => wide ? [along, h / 2 + side] : [w / 2 + side, along]
      helixLit += ((work.phase === 'code' ? 0 : 1) - helixLit) * .04

      for (let i = 0; i < 22; i++) {
        const along = (i + .5) / 22 * length * 1.1 - length * .05, a = i * .52 + turn, side = Math.cos(a) * reach, depth = Math.sin(a)
        const [ax, ay] = put(along, side), [bx, by] = put(along, -side)
        const letter = work.markers[i - 6] || '_', on = letter !== '_' && helixLit > (i - 5) / 11

        const bar = c.createLinearGradient(ax, ay, bx + .01, by)
        bar.addColorStop(0, on ? '#4df5b8' : '#37efab4d')
        bar.addColorStop(1, on ? '#c98bff' : '#b06cf74d')
        c.strokeStyle = bar
        c.lineWidth = (on ? 6 : 3) * size
        c.beginPath()
        c.moveTo(ax, ay)
        c.lineTo(bx, by)
        c.stroke()
        for (const [x, y, z, color] of [[ax, ay, depth, '#4df5b8'], [bx, by, -depth, '#b478ff']].sort((p, q) => p[2] - q[2])) {
          c.globalAlpha = .6 + z * .4
          c.shadowColor = color
          c.shadowBlur = z > 0 ? 14 : 0
          c.fillStyle = color
          c.beginPath()
          c.arc(x, y, (10 + z * 4) * size, 0, 7)
          c.fill()
          c.shadowBlur = 0
          c.globalAlpha = 1
        }
        if (!on || Math.abs(side) < reach * .5) continue
        const [mx, my] = put(along, 0)
        c.fillStyle = '#0b1422'
        c.strokeStyle = '#4df5b8'
        c.lineWidth = 2
        c.beginPath()
        c.arc(mx, my, 15 * size, 0, 7)
        c.fill()
        c.stroke()
        c.fillStyle = '#fff'
        c.font = `700 ${17 * size}px Manrope,"Segoe UI",sans-serif`
        c.textAlign = 'center'
        c.fillText(letter, mx, my + 6 * size)
      }
    })
  }

  /* ---------- pages ---------- */

  const profile = () => `<div class="card"><h3>${t('samd_profile')} ${niceCode(work.code)}</h3>${dnaPlot(work.markers, '#25e8a0', '#7dffd4')}</div>`

  function render() {
    clearInterval(timer)
    pages[work.phase](body())
    body().scrollTop = 0
  }

  async function restart(message) {
    work = fresh()
    const { result } = await call('state')
    if (!root?.isConnected) return
    if (result) state = result
    render()
    if (message) $('.note', root).textContent = message
  }

  const pages = {
    code(view) {
      const full = Math.min(100, state.people / state.capacity * 100)
      view.innerHTML = `<div class="card"><h3 class="lead">${t('samd_code_title')}</h3><p class="mut">${t('samd_code_text')}</p>
          <div class="slots"><input type="text" maxlength="7" autocomplete="off" spellcheck="false" aria-label="${t('samd_code_title')}"><ol aria-hidden="true"></ol></div>
          <p class="err" role="alert"></p><button class="pri" data-search disabled>${t('samd_search')}</button></div>
        <div class="card"><h3>${t('samd_tubes')}</h3>${state.tubes.length ? `<ul class="tubes">${state.tubes.map(tube => `<li><span><b>${esc(tube.name)}</b><span>${esc(tube.number)}</span></span><button class="sec" data-tube="${esc(tube.number)}">${t('samd_register')}</button></li>`).join('')}</ul>` : `<p class="mut">${t('samd_no_tube')}</p>`}<p class="note" role="status"></p></div>
        <div class="card h3"><h3>${t('samd_base')}</h3><div class="row"><div><div class="num">${state.people}</div><p class="mut">${t('samd_people')}</p></div><div style="--s:104px;flex:none">${ring(full, Math.round(full) + ' %', t('samd_of', state.capacity))}</div></div></div>
        <div class="card h3 last"><h3>${t('samd_recent')}</h3>${state.recent.length ? `<ul>${state.recent.map(r => `<li><i></i><b>${esc(niceCode(r.code))}</b><span>${esc(r.at)}</span></li>`).join('')}</ul>` : `<p class="mut">${t('samd_no_recent')}</p>`}</div>`

      const input = $('.slots input', view), slots = $('.slots', view), error = $('.err', view), button = $('[data-search]', view)
      const draw = () => {
        $('ol', slots).innerHTML = [0, 1, 2, '-', 3, 4, 5].map(i => i === '-' ? '<li class="gap">-</li>' : `<li class="${work.code[i] ? 'f' : i === work.code.length ? 'cur' : ''}">${esc(work.code[i])}</li>`).join('')
        button.disabled = work.code.length < 6
      }
      const search = async () => {
        if (work.code.length < 6 || button.disabled) return
        button.disabled = true
        const { result, error: reason } = await call('search', work.code)
        if (!root?.isConnected) return
        if (!result) {
          error.textContent = reason || ''
          slots.classList.remove('no')
          void slots.offsetWidth
          slots.classList.add('no')
          button.disabled = false
          return
        }
        Object.assign(work, { phase: 'search', request: result.request, markers: result.markers, reason: result.reason, people: result.people })
        render()
      }
      input.oninput = () => {
        work.code = input.value = clean(input.value)
        error.textContent = ''
        slots.classList.remove('no')
        draw()
      }
      input.onkeydown = event => { if (event.key === 'Enter') search() }
      button.onclick = search
      draw()
      input.focus({ preventScroll: true })
    },

    /** Le résultat est déjà connu du serveur ; ceci met la recherche en scène. */
    search(view) {
      view.innerHTML = profile() + `<div class="card"><h3>${t('samd_searching')}</h3><div class="row"><div><div class="num" style="font-size:64px" id="left">${state.people}</div><p class="mut">${t('samd_left')}</p></div><div style="--s:140px;flex:none">${ring(0, '0 %', '', 'scan')}</div></div></div>`
      const start = performance.now(), end = work.people.length
      timer = setInterval(() => {
        const part = Math.min(1, (performance.now() - start) / 3400)
        $('#left', root).textContent = Math.round(end + (state.people - end) * (1 - part) ** 2.4)
        setRing('scan', part * 100, Math.round(part * 100) + ' %')
        if (part < 1) return
        work.phase = 'list'
        render()
      }, 60)
    },

    list(view) {
      const again = `<button class="${work.people.length ? 'sec' : 'pri'}" data-new>${t('samd_new')}</button>`
      if (!work.people.length) {
        const many = work.reason === 'too_many_matches'
        view.innerHTML = `<div class="card"><h3 class="lead">${t(many ? 'samd_many' : 'samd_none')}</h3><p class="mut">${t(many ? 'samd_many_text' : 'samd_none_text')}</p><div class="act">${again}</div></div>${profile()}`
        return
      }
      const kept = work.people.length - work.out.size
      view.innerHTML = `<div class="hd"><div><h3 class="lead">${plural('patients', work.people.length)}</h3><p>${t('samd_list_text', readCount(work.markers))}</p></div><div class="act"><button class="pri" data-print>${t(kept ? 'samd_print' : 'samd_print_empty')}</button>${again}</div></div>
        <p class="note bad" role="alert" hidden></p>
        <ul class="cards${work.seen ? ' still' : ''}">${work.people.map((p, i) => personCard(p, i, {
          best: p.percent === work.people[0].percent, markers: work.markers, out: work.out.has(i),
          extra: `<button class="sec" data-row="${i}">${t(work.out.has(i) ? 'samd_restore' : 'samd_remove')}</button>`
        })).join('')}</ul>${profile()}`
      work.seen = true
    },

    printed(view) {
      view.innerHTML = medicalSheet(work.report) + `<p>${t('samd_hand_over')}</p><div class="act" style="margin:0"><button class="pri" data-new>${t('samd_new')}</button></div>`
    }
  }

  async function print(button) {
    button.disabled = true
    // Les numéros de ligne commencent à 1 côté serveur.
    const { result, error } = await call('print', work.request, [...work.out].map(i => i + 1))
    if (!root?.isConnected) return
    if (!result) {
      const note = $('.note', root)
      note.hidden = false
      note.textContent = error || ''
      button.disabled = false
      return
    }
    work.report = result
    work.phase = 'printed'
    render()
  }

  async function register(button) {
    button.disabled = true
    const { result, error } = await call('register', button.dataset.tube)
    if (!root?.isConnected) return
    if (result) return restart(t('samd_registered', result.name))
    const note = $('.note', root)
    note.textContent = error || ''
    note.classList.add('bad')
    button.disabled = false
  }

  function toggle(index) {
    work.out.has(index) ? work.out.delete(index) : work.out.add(index)
    const top = body().scrollTop
    render()
    body().scrollTop = top
    $(`[data-row="${index}"]`, root).focus({ preventScroll: true })
  }

  const samdGradient = '<svg width="0" height="0" style="position:absolute" aria-hidden="true"><linearGradient id="grm"><stop stop-color="#b06cf7"/><stop offset="1" stop-color="#37efab"/></linearGradient></svg>'

  function medicalSheet(report) {
    return `<div class="sheet"><h3>${t('samd_report', report.number)}</h3><p>${t('samd_report_code', niceCode(report.code))}</p>
      ${report.people.length ? `<ul>${report.people.map(p => `<li>${photo(p)}<span>${esc(p.name)}</span><b>${p.percent} %</b></li>`).join('')}</ul>` : `<p class="nobody">${t('samd_nobody')}</p>`}
      <p>${esc(t('samd_signed', report.medic))}</p><p>${esc(report.at)}</p></div>`
  }

  screens.samd = {
    open(section, data) {
      root = section
      state = data
      work = fresh()
      root.className = 'monitor'
      root.innerHTML = `<div class="lab med">${samdGradient}<canvas id="au" aria-hidden="true"></canvas><div class="shell"><div class="nav">${icon('dna')}<h2>${t('samd')}</h2><div class="ava"><span>${esc(state.medic)}</span><button class="sec" data-quit>${t('close')}</button></div></div><div class="grid"><div class="card adn"><canvas id="hx" aria-hidden="true"></canvas></div><div id="wd"></div></div></div></div>`
      root.onclick = event => {
        const button = event.target.closest('button')
        if (!button || button.disabled) return
        const { dataset } = button
        if ('quit' in dataset) quit()
        else if ('new' in dataset) restart()
        else if ('print' in dataset) print(button)
        else if (dataset.tube) register(button)
        else if (dataset.row) toggle(Number(dataset.row))
      }
      watcher = new ResizeObserver(() => { if (root) aurora($('#au', root)) })
      watcher.observe($('#au', root))
      render()
      helix($('#hx', root))
    },
    leave() {
      clearInterval(timer)
      watcher?.disconnect()
      root = null
    }
  }

  // Compte rendu papier
  screens.medical = {
    open(section, report) {
      section.className = 'sheet-wrap'
      section.innerHTML = `<div class="lab med note-paper">${medicalSheet(report)}<button class="sec">${t('close')}</button></div>`
      $('button', section).onclick = quit
    }
  }
}
