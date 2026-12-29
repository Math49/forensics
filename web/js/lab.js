'use strict'
// Écran du labo SAPD : accueil, mini-jeux, recherche et rapports.

{
  let root, state, tab, seal, report, job, timers = []

  const MAX_LOST = 2
  const say = (text, bad) => {
    const node = $('#msg', root)
    if (!node) return
    node.textContent = text
    node.className = 'msg' + (bad ? ' bad' : '')
  }
  const stopTimers = () => {
    timers.forEach(clearInterval)
    timers = []
  }
  const waiting = () => state.seals.filter(s => s.state === 'sealed')
  const quality = s => s.kind === 'casing' ? '<span></span>' : `<span class="barr" title="${t('quality')} ${s.quality} %"><u style="--w:${s.quality}%"></u></span>`

  /* ---------- cadre ---------- */

  const side = () => `${gradient}<nav class="side"><h2>${icon('badge')}<span>${t('lab')}</span></h2>
    ${[['home', 'home', 0], ['seals', 'print', waiting().length], ['reports', 'report', 0]].map(([key, pic, count]) =>
    `<button data-tab="${key}" aria-label="${t(key)}"${tab === key ? ' aria-current="page"' : ''}>${icon(pic)}<span>${t(key)}</span>${count ? `<u>${count}</u>` : ''}</button>`).join('')}
    <button class="leave" data-tab="leave" aria-label="${t('close')}">${icon('leave')}<span>${t('close')}</span></button>
    <div class="me"><div>${esc(state.officer)}<span>SAPD</span></div></div></nav>`

  function render() {
    live = null
    stopTimers()
    $('.lab', root).innerHTML = side() + '<div class="scroll"></div>'
    const view = $('.scroll', root)
    if (report) return showReport(view)
    if (tab === 'home') return home(view)
    if (tab === 'seals') return seals(view)
    reports(view)
  }

  function clicked(event) {
    const button = event.target.closest('[data-tab],[data-seal],[data-report]')
    if (!button || button.disabled) return
    const { tab: to, seal: number, report: id } = button.dataset
    if (to === 'leave') return quit()
    if (id) return openReport(id)
    if (number) return begin(number)
    report = null
    tab = to
    refresh()
  }

  async function refresh() {
    const { result } = await call('state')
    if (result) state = result
    if (root?.isConnected && !job) render()
  }

  /* ---------- pages ---------- */

  const sealRow = s => {
    const label = s.state === 'sealed' ? t('todo') : s.state === 'analysing' ? t('running') : t('ready')
    const action = s.state === 'sealed' ? `data-seal="${esc(s.seal)}"` : s.report ? `data-report="${esc(s.report)}"` : 'disabled'
    return `<li><button ${action}><span class="dot ${s.kind}">${icon(s.kind)}</span><span><b>${esc(s.origin)}</b><span>${esc(s.seal)}${s.caseRef ? `, ${esc(s.caseRef)}` : ''}</span></span>${quality(s)}<span class="chip${s.report ? ' ok' : ''}">${label}</span></button></li>`
  }
  const reportRow = r => `<li><button data-report="${esc(r.number)}"><span class="dot ${r.kind}">${icon(r.kind)}</span><span><b>${esc(r.origin)}</b><span>${esc(r.number)}${r.caseRef ? `, ${esc(r.caseRef)}` : ''}</span></span><span></span><span class="mut">${esc(r.at)}</span></button></li>`
  const sealList = () => state.seals.length ? `<ul class="queue">${state.seals.map(sealRow).join('')}</ul>` : `<p class="empty">${t('no_seals')}</p>`
  const reportList = list => list.length ? `<ul class="queue">${list.map(reportRow).join('')}</ul>` : `<p class="empty">${t('no_reports')}</p>`

  const curve = values => {
    const w = 600, h = 86, top = Math.max(1, ...values)
    const y = v => h - 8 - v / top * (h - 24)
    const line = values.map((v, i) => {
      const x = i / (values.length - 1) * w, before = (i - 1) / (values.length - 1) * w, mid = (x + before) / 2
      return i ? `C${mid} ${y(values[i - 1])} ${mid} ${y(v)} ${x} ${y(v)}` : `M0 ${y(v)}`
    }).join('')
    return `<svg class="area" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" aria-hidden="true"><defs><linearGradient id="ag" x2="0" y2="1"><stop stop-color="#2f7dff" stop-opacity=".6"/><stop offset="1" stop-color="#2f7dff" stop-opacity="0"/></linearGradient></defs><path d="${line}L${w} ${h}L0 ${h}z" fill="url(#ag)"/><path d="${line}" fill="none" stroke="#5fb4ff" stroke-width="2.500" vector-effect="non-scaling-stroke"/></svg>`
  }

  function home(view) {
    const days = t('days').split(','), top = Math.max(1, ...state.week.map(d => d.total))
    const left = waiting().length
    const station = kind => {
      const m = state.machines[kind]
      return `<div class="unit"><span class="dot ${kind}">${icon(kind)}</span><div><b>${t('station_' + kind)}</b><p class="mut">${m ? esc(m.seal) : t('free')}</p></div><div style="--s:62px">${ring(m ? (1 - m.left / m.total) * 100 : 0, m ? t('seconds', m.left) : '–', '', 'machine_' + kind)}</div></div>`
    }
    view.className = 'home'
    view.innerHTML = `<div class="card hi"><time>${esc(state.time)}</time><p>${t('hello')}</p><b>${esc(state.officer)}</b><p>${plural('waiting', left)}</p>${curve(state.week.map(d => d.total))}</div>
      <div class="card w5"><h3>${t('machines')}</h3>${station('blood')}${station('print')}${station('casing')}<p class="mut">${state.people} ${t('people')}</p></div>
      <div class="card w7"><h3>${t('seals')}</h3>${sealList()}</div>
      <div class="card w5"><h3>${t('week')}</h3><ul class="week">${state.week.map((d, i) => `<li style="--h:${4 + d.total / top * 130}px;--i:${i}"${i === 6 ? ' class="now"' : ''}>${d.total}<i></i>${days[d.day]}</li>`).join('')}</ul></div>
      <div class="card w12"><h3>${t('reports')}</h3>${reportList(state.reports.slice(0, 5))}</div>`
    for (const [kind, m] of Object.entries(state.machines)) follow('machine_' + kind, m)
  }

  const seals = view => { view.innerHTML = `<div class="card"><h3>${t('seals')}</h3>${sealList()}</div>` }
  const reports = view => { view.innerHTML = `<div class="card"><h3>${t('reports')}</h3>${reportList(state.reports)}</div>` }

  /** Décompte affiché. Le serveur seul décide quand le rapport est prêt. */
  function follow(id, machine) {
    const start = performance.now() - (machine.total - machine.left) * 1000
    timers.push(setInterval(() => {
      const spent = (performance.now() - start) / 1000
      setRing(id, Math.min(1, spent / machine.total) * 100, t('seconds', Math.max(0, Math.ceil(machine.total - spent))))
    }, 250))
  }

  async function openReport(number) {
    const { result, error } = await call('report', number)
    if (!root.isConnected) return
    if (error) return fail(error)
    job = null
    report = result
    tab = 'reports'
    render()
  }

  function showReport(view) {
    view.className = 'end'
    view.innerHTML = reportView(report) + `<div class="act all"><button class="pri">${t('print')}</button><span class="note"></span></div>`
    $('.act button', view).onclick = async event => {
      event.target.disabled = true
      const { result, error } = await call('print', report.number)
      const note = $('.note', view)
      note.textContent = result ? t('printed') : error
      note.classList.toggle('bad', !result)
    }
  }

  function fail(text) {
    job = null
    render()
    $('.lab > :last-child', root).insertAdjacentHTML('afterbegin', `<p class="card note bad${tab === 'home' ? ' w12' : ''}" role="alert">${esc(text)}</p>`)
  }

  /* ---------- analyse ---------- */

  async function begin(number) {
    if (job) return
    job = { seal: number, opening: true }
    seal = state.seals.find(s => s.seal === number)
    tab = 'seals'
    const { result, error } = await call('start', number)
    if (!root?.isConnected) return
    if (error || !result) return fail(error || '')
    if (result.report) return openReport(result.report)
    if (result.unusable) return search({ seal: number, left: 1, total: 1 })
    job = { seal: number, kind: result.kind, token: result.token, need: result.need, mask: result.mask, seed: result.seed, serial: result.serial, caliber: result.caliber, errors: 0 }
    bench(0)
    if (job.kind === 'blood') blood()
    else if (job.kind === 'casing') casing()
    else mark()
  }

  function blood() {
    const current = job, tools = { panel, say }
    bloodGames.spin(tools, errors => {
      if (job !== current) return
      bench(1)
      bloodGames.peaks(tools, job, (missed, wrong) => {
        if (job === current) submit(missed + Math.floor((wrong + errors) / 3))
      })
    })
  }

  function casing() {
    const current = job
    microscope({ panel, say }, job, answer => { if (job === current) submit(answer) })
  }

  const STEPS = {
    blood: ['step_spin', 'step_peaks', 'step_sequence'],
    print: ['step_mark', 'step_overlay', 'step_search'],
    casing: ['step_focus', 'step_report']
  }
  const WAITING = { blood: 'sequence', print: 'search', casing: 'compare' }

  function bench(step) {
    live = null
    stopTimers()
    const names = STEPS[job.kind || seal.kind]
    $('.lab', root).innerHTML = side() + `<div class="desk"><div class="top"><div class="pills"><button aria-current="true">${esc(seal.origin)}</button></div><ol class="steps">${names.map((name, i) => `<li class="${i < step ? 'ok' : i === step ? 'on' : ''}"><i></i>${t(name)}</li>`).join('')}</ol></div><div id="job"></div></div>`
  }

  const panel = (key, extra, gauge) => {
    $('#job', root).innerHTML = `<div class="inst"><div class="card"><canvas role="img" aria-label="${t(key + '_title')}"></canvas></div><aside><div class="card do"><h3>${t(key + '_title')}</h3><p>${t(key + '_text')}</p>${extra}<p class="msg" id="msg" aria-live="polite"></p></div><div class="card gz" style="align-items:center">${gauge}</div><div class="card info2"><div class="row"><div><b>${esc(seal.origin)}</b><div class="mut">${esc(seal.seal)}</div></div>${seal.kind === 'casing' ? '' : `<div style="--s:70px;flex:none">${ring(seal.quality, seal.quality + ' %')}</div>`}</div></div></aside></div>`
    return $('#job canvas', root)
  }

  /** Papier blanc centré : rend échelle et décalages */
  const fit = (w, h) => {
    const k = Math.min((w - 24) / PRINT_W, (h - 24) / PRINT_H)
    return [k, (w - PRINT_W * k) / 2, (h - PRINT_H * k) / 2]
  }

  /** Jeu 1 : trouver à la loupe les fins de crête et les bifurcations */
  function mark() {
    const current = job, art = ridges(job.seed), all = minutiae(job.seed), wanted = all.slice(0, job.need)
    const found = [], wrong = []
    let pointer = null, hint = null, done = false
    const canvas = panel('mark', `<button class="sec" id="tip">${t('show')}</button>`, `<div style="--s:116px">${ring(0, '0', t('of', job.need), 'nb')}</div>`)

    $('#tip', root).onclick = () => {
      if (done || hint) return
      hint = wanted.find(p => !found.includes(p))
      job.errors++
      say(t('show_done'))
    }

    const paint = (c, time) => {
      c.drawImage(art, 0, 0)
      c.lineWidth = 3
      c.strokeStyle = '#1a3fc4'
      for (const [x, y] of found) {
        c.beginPath()
        c.arc(x, y, 10, 0, 7)
        c.moveTo(x, y - 10)
        c.lineTo(x, y - 22)
        c.stroke()
      }
      c.strokeStyle = '#c4152f'
      for (const [x, y] of wrong) {
        c.beginPath()
        c.moveTo(x - 6, y - 6)
        c.lineTo(x + 6, y + 6)
        c.moveTo(x + 6, y - 6)
        c.lineTo(x - 6, y + 6)
        c.stroke()
      }
      if (hint) {
        c.strokeStyle = '#e0a800'
        c.lineWidth = 4
        c.beginPath()
        c.arc(hint[0], hint[1], 24 + Math.sin(time * 5) * 4, 0, 7)
        c.stroke()
      }
    }

    stage(canvas, (c, w, h, time) => {
      const [k, ox, oy] = fit(w, h)
      c.save()
      c.translate(ox, oy)
      c.scale(k, k)
      c.fillStyle = '#e9eefb'
      c.beginPath()
      c.roundRect(-6, -6, PRINT_W + 12, PRINT_H + 12, 8)
      c.fill()
      paint(c, time)
      if (done) {
        c.strokeStyle = '#1a3fc4'
        c.lineWidth = 1.5
        c.beginPath()
        found.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y))
        c.closePath()
        c.stroke()
      } else {
        const y = time * 90 % PRINT_H
        c.fillStyle = '#2b5cff22'
        c.fillRect(0, y - 26, PRINT_W, 26)
        c.fillStyle = '#2b5cff'
        c.fillRect(0, y, PRINT_W, 1.5)
      }
      c.restore()

      if (!pointer || done) return
      const [px, py] = pointer, r = Math.min(92, w * .22), zoom = 2.4
      c.save()
      c.beginPath()
      c.arc(px, py, r, 0, 7)
      c.fillStyle = '#fff'
      c.fill()
      c.clip()
      c.translate(px, py)
      c.scale(k * zoom, k * zoom)
      c.translate(-(px - ox) / k, -(py - oy) / k)
      paint(c, time)
      c.restore()
      c.beginPath()
      c.arc(px, py, r, 0, 7)
      c.strokeStyle = '#0d1016'
      c.lineWidth = 7
      c.stroke()
      c.strokeStyle = '#fff'
      c.lineWidth = 2
      c.stroke()
      c.fillStyle = '#c4152f'
      c.beginPath()
      c.arc(px, py, 3, 0, 7)
      c.fill()
    }, (name, x, y, w, h) => {
      pointer = name === 'leave' ? null : [x, y]
      if (name !== 'down' || done) return
      const [k, ox, oy] = fit(w, h), u = (x - ox) / k, v = (y - oy) / k
      const hit = all.find(p => !found.includes(p) && Math.hypot(p[0] - u, p[1] - v) < 13)

      if (hit) {
        found.push(hit)
        if (hit === hint || !wanted.some(p => !found.includes(p))) hint = null
        say(t(all.indexOf(hit) % 2 ? 'fork' : 'ending'))
        setRing('nb', found.length / job.need * 100, String(found.length))
        if (found.length < job.need) return
        done = true
        say(t('all_marked'))
        setTimeout(() => { if (job === current) { bench(1); overlay() } }, 1100)
      } else if (((u - 180) / 168) ** 2 + ((v - 225) / 214) ** 2 < 1) {
        job.errors++
        const cross = [u, v]
        wrong.push(cross)
        setTimeout(() => wrong.splice(wrong.indexOf(cross), 1), 900)
        say(t('wrong'), true)
      }
    })
  }

  /** Jeu 2 : amener la trace sur la référence */
  function overlay() {
    const current = job, blue = ridges(job.seed, '#2f6bff'), orange = ridges(job.seed, '#ff9a3c'), next = random(job.seed + 21)
    const sign = () => next() < .5 ? -1 : 1
    let dx = sign() * (34 + next() * 30), dy = sign() * (26 + next() * 26), angle = Math.round(sign() * (18 + next() * 16)), grab = null, k = 1, lock = 0
    const canvas = panel('overlay', `<label for="rot">${t('rotation')}<input type="range" id="rot" min="-45" max="45" step="0.5" value="${angle}"></label>`, `<div style="--s:128px">${ring(0, '0 %', t('match'), 'co')}</div>`)
    canvas.style.cursor = 'grab'
    const slider = $('#rot', root)
    slider.oninput = () => { if (!lock) angle = +slider.value }

    stage(canvas, (c, w, h, time) => {
      k = Math.min((w - 24) / PRINT_W, (h - 24) / PRINT_H)
      const away = Math.hypot(dx, dy)
      const score = Math.round(100 * Math.exp(-(away / 60 + Math.abs(angle) / 30) * 1.6))
      if (!lock) setRing('co', score, score + ' %')
      if (!lock && !grab && away < 7 && Math.abs(angle) < 3) {
        lock = time
        slider.disabled = true
        say(t('locked'))
        setTimeout(() => { if (job === current) submit(Math.floor(job.errors / 3)) }, 1400)
      }
      if (lock) {
        dx *= .85
        dy *= .85
        angle *= .85
      }
      c.save()
      c.translate(w / 2, h / 2)
      c.scale(k, k)
      c.drawImage(blue, -PRINT_W / 2, -PRINT_H / 2)
      c.globalCompositeOperation = 'lighter'
      c.translate(dx, dy)
      c.rotate(angle * Math.PI / 180)
      c.drawImage(orange, -PRINT_W / 2, -PRINT_H / 2)
      c.restore()
      if (lock) {
        c.fillStyle = '#fff'
        c.fillRect(w / 2 - PRINT_W * k / 2, h / 2 + ((time - lock) / 1.2 * 2 - 1) * PRINT_H * k / 2, PRINT_W * k, 3)
      }
    }, (name, x, y) => {
      if (lock) return
      if (name === 'down') grab = [x, y]
      else if (name === 'move' && grab) {
        dx += (x - grab[0]) / k
        dy += (y - grab[1]) / k
        grab = [x, y]
      } else if (name !== 'move') grab = null
    })
  }

  /** Marqueurs perdus, ou numéro lu pour une douille */
  async function submit(answer) {
    const current = job
    const { result, error } = await call('finish', job.token, typeof answer === 'number' ? Math.min(MAX_LOST, answer) : answer)
    if (job !== current || !root?.isConnected) return
    if (error || !result) return fail(error || '')
    if (result.report) return openReport(result.report)
    search({ seal: job.seal, left: result.left ?? 1, total: result.total ?? 1 })
  }

  /** Attente du serveur : la recherche continue même si l'agent part */
  function search(machine) {
    const kind = seal.kind
    job = { seal: machine.seal, kind, searching: true }
    bench(STEPS[kind].length - 1)
    const canvas = panel(WAITING[kind], '', `<div style="--s:128px">${ring(0, t('seconds', machine.left), '', 'machine')}</div>`)
    canvas.style.cursor = 'default'
    follow('machine', machine)

    if (kind === 'blood') return sequencer(canvas)
    if (kind === 'casing') return casingScan(canvas)
    const reference = ridges(seal.quality + 3, '#5fb4ff')
    stage(canvas, (c, w, h, time) => {
      // Fiches du fichier qui défilent, comparées une à une
      const size = Math.min(h * .62, w * .4), gap = size * .92, shift = time * 1.6 % 1
      for (let i = -3; i <= 3; i++) {
        const x = w / 2 + (i - shift + .5) * gap, near = Math.max(0, 1 - Math.abs(x - w / 2) / (gap * 1.8))
        const width = size * .72 * (.72 + near * .28), height = size * (.72 + near * .28)
        c.globalAlpha = .12 + near * .88
        c.fillStyle = '#0d1a36'
        c.beginPath()
        c.roundRect(x - width / 2, h / 2 - height / 2, width, height, 12)
        c.fill()
        c.drawImage(ridges(2 + (Math.floor(time * 1.6) + i + 700) % 9, '#8fa3c9'), x - width * .4, h / 2 - height * .43, width * .8, height * .86)
      }
      c.globalAlpha = .55
      c.drawImage(reference, w / 2 - size * .33, h / 2 - size * .41, size * .66, size * .82)
      c.globalAlpha = 1
      c.strokeStyle = '#4cc3ff'
      c.lineWidth = 3
      c.strokeRect(w / 2 - size * .4, h / 2 - size * .54, size * .8, size * 1.08)
    })
  }

  /** Électrophorèse : des bandes de couleur descendent dans dix colonnes. */
  function sequencer(canvas) {
    const next = random(seal.quality + 11)
    const bands = Array.from({ length: 70 }, () => ({ lane: Math.floor(next() * 10), at: next(), speed: .05 + next() * .05, dye: DYES[Math.floor(next() * 4)] }))
    stage(canvas, (c, w, h, time) => {
      const width = Math.min(68, (w - 60) / 10), left = w / 2 - width * 5
      for (let i = 0; i < 10; i++) {
        c.fillStyle = '#ffffff0b'
        c.beginPath()
        c.roundRect(left + i * width + 5, 24, width - 10, h - 48, 10)
        c.fill()
      }
      for (const b of bands) {
        const part = (b.at + time * b.speed) % 1
        c.globalAlpha = Math.sin(part * Math.PI)
        c.fillStyle = c.shadowColor = b.dye
        c.shadowBlur = 14
        c.beginPath()
        c.roundRect(left + b.lane * width + 11, 32 + part * (h - 72), width - 22, 7, 3)
        c.fill()
      }
      c.shadowBlur = 0
      c.globalAlpha = 1
      const y = 24 + (time * .22 % 1) * (h - 48)
      c.fillStyle = '#4cc3ff'
      c.fillRect(left, y, width * 10, 2)
    })
  }

  window.addEventListener('keydown', event => {
    if (event.key !== ' ' || event.repeat || !job?.press) return
    event.preventDefault()
    job.press()
  })

  screens.lab = {
    open(section, data) {
      root = section
      state = data
      tab = 'home'
      report = job = null
      root.className = 'monitor'
      root.innerHTML = '<div class="lab"></div>'
      root.onclick = clicked
      render()
    },
    ready({ number, seal: finished }) {
      if (job?.searching && job.seal === finished) openReport(number)
      else if (!job) refresh()
    },
    leave() {
      stopTimers()
      root = job = null
    }
  }
}
