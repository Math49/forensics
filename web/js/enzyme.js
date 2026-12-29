'use strict'
// Solution enzymatique : mousse, temps d'action, puis essuyage. Le résultat n'est jamais annoncé.

screens.enzyme = {
  open(root, data) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root), begun = performance.now(), next = random(data.seed || 1)

    const W = 640, H = 460, CX = 320, CY = 230, RX = 210, RY = 140
    const spots = []
    for (let y = CY - RY; y <= CY + RY; y += 30) {
      for (let x = CX - RX; x <= CX + RX; x += 30) {
        if (((x - CX) / RX) ** 2 + ((y - CY) / RY) ** 2 <= 1) spots.push({ x: x + next() * 10 - 5, y: y + next() * 10 - 5, r: 20 + next() * 12, foam: 0, wiped: false, light: next() })
      }
    }
    // Zone verte de la réaction, différente à chaque fois
    const best = 55 + next() * 22, WIDTH = 9
    let step = 0, view = [1, 0, 0], mouse = null, last = null, held = false, level = 0, before = 0
    let spill = 0, reaction = 0, smear = 0, ended = false

    function setStep(value) {
      step = value
      held = false
      const name = ['foam', 'react', 'wipe', 'dry'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p>`
      const meter = (id, text) => `<div class="meter" data-m="${id}"><div><span>${t(text)}</span><span>0 %</span></div><i><b></b></i></div>`
      $('.tray', root).innerHTML = [meter('cover', 'foam_cover') + meter('spill', 'foam_spill'),
        `<div class="meter gauge"><div><span>${t('react_level')}</span></div><i><u style="left:${best - WIDTH}%;width:${WIDTH * 2}%"></u><b></b></i></div><button class="go">${t('rinse')}</button>`,
        meter('cover', 'wipe_cover') + meter('spill', 'wipe_smear'), ''][step] + (step < 3 ? `<button class="quit">${t('cancel')}</button>` : '')
      if (step < 3) $('.quit', root).onclick = quit
      if (step === 1) $('.go', root).onclick = rinse
      if (step === 3) setTimeout(finish, Math.max(900, data.seconds * 1000 + 200 - (performance.now() - begun)))
    }

    const setMeter = (id, value, bad) => {
      const box = $(`[data-m=${id}]`, root)
      if (!box) return
      $('span:last-child', box).textContent = Math.round(value) + ' %'
      $('b', box).style.width = Math.min(100, value) + '%'
      box.classList.toggle('bad', !!bad)
    }

    function rinse() {
      if (step !== 1) return
      reaction = Math.max(0, Math.abs(level - best) - WIDTH)
      setStep(2)
    }

    async function finish() {
      if (ended || !root.isConnected) return
      ended = true
      const score = 1 - Math.min(.3, spill / 100) - Math.min(.4, reaction ? .22 + reaction / 100 : 0) - Math.min(.3, smear / 100)
      const { result, error } = await call('finish', score)
      if (!root.isConnected) return
      live = null
      root.innerHTML = `<div class="sealed plain" role="status"><h2>${esc(result ? t('clean_done') : error)}</h2><p>${result ? t('clean_unsure') : ''}</p><button>${t('close')}</button></div>`
      $('button', root).onclick = quit
    }

    setStep(0)
    stage(canvas, (c, w, h, time) => {
      const k = Math.min((w - 40) / W, (h - 110) / H)
      view = [k, (w - W * k) / 2, (h - H * k) / 2 - 20]
      const passed = before ? Math.min(.1, time - before) : 0
      before = time
      if (step === 1) {
        level += passed * 11
        $('.gauge b', root).style.width = Math.min(100, level) + '%'
        if (level >= 100) rinse()
      }
      c.translate(view[1], view[2])
      c.scale(k, k)

      if (step === 0) {
        c.setLineDash([9, 9])
        c.lineWidth = 3
        c.strokeStyle = '#ffffffb0'
        c.beginPath()
        c.ellipse(CX, CY, RX + 22, RY + 22, 0, 0, 7)
        c.stroke()
        c.setLineDash([])
      }
      for (const s of spots) {
        if (step === 3) s.foam *= .97
        if (s.foam < .02) {
          if (step === 0) {
            c.fillStyle = '#ffffff80'
            c.beginPath()
            c.arc(s.x, s.y, 3, 0, 7)
            c.fill()
          }
          continue
        }
        if (s.wiped) s.foam *= .8
        const active = step === 1 ? 1 + Math.sin(time * 5 + s.light * 20) * .07 : 1, r = s.r * s.foam * active
        const shine = c.createRadialGradient(s.x - r * .35, s.y - r * .4, 1, s.x, s.y, r)
        const tint = step ? Math.min(1, level / 100) : 0
        shine.addColorStop(0, '#fff')
        shine.addColorStop(1, `rgba(${215 - tint * 45},${240 - tint * 4},${245 - tint * 75},.82)`)
        c.fillStyle = shine
        c.beginPath()
        c.arc(s.x, s.y, r, 0, 7)
        c.fill()
      }

      if (!mouse || step === 1 || step === 3) return
      c.save()
      c.translate(mouse[0], mouse[1])
      if (step === 0) {
        if (held) {
          c.fillStyle = '#ffffff50'
          c.beginPath()
          c.moveTo(20, -46)
          c.lineTo(-26, 10)
          c.lineTo(22, 26)
          c.fill()
        }
        c.rotate(.55)
        c.fillStyle = '#2b323d'
        c.beginPath()
        c.roundRect(-13, -72, 40, 26, 6)
        c.fill()
        c.fillStyle = '#d7e95b'
        c.beginPath()
        c.roundRect(-8, -46 - 100, 34, 82, 8)
        c.fill()
      } else {
        c.rotate(-.2)
        c.fillStyle = '#e9ecef'
        c.shadowColor = '#0008'
        c.shadowBlur = 16
        c.beginPath()
        c.roundRect(-50, -34, 100, 68, 16)
        c.fill()
        c.shadowBlur = 0
        c.strokeStyle = '#b9c4cd'
        c.lineWidth = 2
        for (let i = -2; i <= 2; i++) {
          c.beginPath()
          c.moveTo(i * 18 - 8, -28)
          c.quadraticCurveTo(i * 18 + 8, 0, i * 18 - 6, 28)
          c.stroke()
        }
      }
      c.restore()
    }, (name, x, y) => {
      if (name === 'leave') {
        mouse = null
        held = false
        return
      }
      mouse = [(x - view[1]) / view[0], (y - view[2]) / view[0]]
      if (name === 'down') {
        held = true
        last = null
      }
      if (name === 'up') held = false
      if (!held || step === 1 || step === 3) return

      const now = performance.now()
      if (step === 0) {
        if (((mouse[0] - CX) / (RX + 34)) ** 2 + ((mouse[1] - CY) / (RY + 34)) ** 2 > 1) spill = Math.min(100, spill + 1.2)
        for (const s of spots) if (Math.hypot(s.x - mouse[0], s.y - mouse[1]) < 36) s.foam = Math.min(1, s.foam + .34)
        setMeter('spill', spill, spill > 12)
        const done = spots.filter(s => s.foam > .6).length / spots.length * 100
        setMeter('cover', done)
        if (done === 100) setStep(1)
      } else {
        // Un chiffon passé trop vite étale au lieu d'enlever.
        if (last && now > last[2]) {
          const speed = Math.hypot(mouse[0] - last[0], mouse[1] - last[1]) / (now - last[2])
          if (speed > 1.6) smear = Math.min(100, smear + 1.5)
        }
        last = [mouse[0], mouse[1], now]
        for (const s of spots) if (Math.hypot(s.x - mouse[0], s.y - mouse[1]) < 48) s.wiped = true
        setMeter('spill', smear, smear > 12)
        const done = spots.filter(s => s.wiped).length / spots.length * 100
        setMeter('cover', done)
        if (done === 100) setStep(3)
      }
    })
  }
}
