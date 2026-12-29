'use strict'
// Prise de sang : garrot, désinfection, aiguille, tube.

screens.draw = {
  open(root) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root)

    const W = 1000, H = 560
    const SPOT = [560, 292]                       // pli du coude
    const vein = x => 292 + 16 * Math.sin((x - 470) / 90)
    let step = 0, view = [1, 0, 0], held = false, mouse = null, before = 0
    let tight = 0, fill = 0, needle = null, busy = false
    const clean = Array.from({ length: 40 }, (_, i) => ({ x: SPOT[0] + (i % 8 - 3.5) * 22, y: SPOT[1] + (Math.floor(i / 8) - 2) * 22, ok: false }))

    const say = (text, bad) => {
      const node = $('.say .live', root)
      node.textContent = text
      node.classList.toggle('warn', !!bad)
    }
    const setMeter = value => {
      $('.meter div span:last-child', root).textContent = Math.round(value) + ' %'
      $('.meter b', root).style.width = value + '%'
    }

    function setStep(value) {
      step = value
      held = false
      const name = ['garrot', 'disinfect', 'needle', 'fill'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p><p class="live"></p>`
      $('.tray', root).innerHTML = `<div class="meter"${step === 2 ? ' hidden' : ''}><div><span>${t(name + '_meter')}</span><span>0 %</span></div><i><b></b></i></div><button class="quit">${t('cancel')}</button>`
      $('.quit', root).onclick = quit
    }

    async function finish() {
      if (busy) return
      busy = true
      const { result, error } = await call('finish')
      if (!root.isConnected) return
      live = null
      root.innerHTML = `<div class="sealed" role="status"><h2>${esc(error || t('tube_done'))}</h2>${result ? `<ul><li>${esc(result.tube)}</li></ul><p>${t('tube_next')}</p>` : ''}<button>${t('close')}</button></div>`
      $('button', root).onclick = quit
    }

    function arm(c) {
      const skin = c.createLinearGradient(0, 170, 0, 420)
      skin.addColorStop(0, '#e3b594')
      skin.addColorStop(.45, '#cf9a77')
      skin.addColorStop(1, '#8d5f45')
      c.fillStyle = skin
      c.beginPath()
      c.moveTo(-40, 236)
      c.bezierCurveTo(180, 216, 380, 160, 570, 178)
      c.bezierCurveTo(740, 180, 860, 160, 1040, 150)
      c.lineTo(1040, 452)
      c.bezierCurveTo(860, 440, 740, 412, 570, 408)
      c.bezierCurveTo(380, 420, 180, 366, -40, 350)
      c.fill()
      c.strokeStyle = '#7d4f3960'
      c.lineWidth = 4
      c.beginPath()
      c.moveTo(596, 214)
      c.quadraticCurveTo(622, 290, 598, 372)
      c.stroke()

      // La veine ressort quand le garrot est serré.
      c.strokeStyle = `rgba(62,92,132,${.12 + (step ? .4 : tight / 100 * .4)})`
      c.lineWidth = 13
      c.lineCap = 'round'
      c.beginPath()
      for (let x = 250; x <= 740; x += 10) x === 250 ? c.moveTo(x, vein(x)) : c.lineTo(x, vein(x))
      c.stroke()
    }

    setStep(0)
    stage(canvas, (c, w, h, time) => {
      const dt = Math.min(.05, time - (before || time))
      before = time
      const k = Math.min(w / W, (h - 80) / H)
      view = [k, (w - W * k) / 2, (h - H * k) / 2 - 20]
      c.translate(view[1], view[2])
      c.scale(k, k)
      arm(c)

      if (step === 0) {
        if (held) {
          tight = Math.min(100, tight + 46 * dt)
          setMeter(tight)
        }
        c.strokeStyle = '#ffffff70'
        c.setLineDash([8, 10])
        c.lineWidth = 2
        if (!tight) c.strokeRect(770, 140, 66, 320)
        c.setLineDash([])
      }
      if (tight || step) {
        const pinch = tight / 100 * 14
        c.fillStyle = '#2f7fb8'
        c.beginPath()
        c.roundRect(776, 150 + pinch, 54, 300 - pinch * 2, 12)
        c.fill()
        c.fillStyle = '#ffffff2e'
        c.fillRect(784, 156 + pinch, 8, 288 - pinch * 2)
      }
      if (step === 1) {
        for (const p of clean) {
          c.fillStyle = p.ok ? '#d8944a55' : '#ffffff1c'
          c.beginPath()
          c.arc(p.x, p.y, p.ok ? 17 : 4, 0, 7)
          c.fill()
        }
        if (mouse) {
          c.fillStyle = '#f7f7f2'
          c.beginPath()
          c.roundRect(mouse[0] - 28, mouse[1] - 22, 56, 44, 12)
          c.fill()
          c.fillStyle = '#c98a4488'
          c.beginPath()
          c.ellipse(mouse[0], mouse[1] + 4, 18, 13, 0, 0, 7)
          c.fill()
        }
      }

      const at = needle || (step === 2 && mouse)
      if (at) {
        c.save()
        c.translate(at[0], at[1])
        c.rotate(-.42)
        c.strokeStyle = '#e6ebf0'
        c.lineWidth = 3.5
        c.beginPath()
        c.moveTo(needle ? -20 : 0, 0)
        c.lineTo(-74, 0)
        c.stroke()
        c.fillStyle = '#54b87c'
        c.fillRect(-100, -9, 28, 18)
        c.fillStyle = '#e8f3f536'
        c.strokeStyle = '#e8f3f5'
        c.lineWidth = 2.5
        c.beginPath()
        c.roundRect(-270, -19, 172, 38, 10)
        c.fill()
        c.stroke()
        c.fillStyle = '#8d1216'
        c.fillRect(-266 + 164 * (1 - fill / 100), -15, 164 * fill / 100, 30)
        c.fillStyle = '#7a5cc8'
        c.fillRect(-296, -22, 30, 44)
        c.restore()
      }
      if (step === 3 && held && fill < 100) {
        fill = Math.min(100, fill + 40 * dt)
        setMeter(fill)
        if (fill === 100) {
          say(t('fill_done'))
          setTimeout(finish, 700)
        }
      }
    }, (name, x, y) => {
      if (name === 'leave') {
        mouse = null
        held = false
        return
      }
      mouse = [(x - view[1]) / view[0], (y - view[2]) / view[0]]
      const released = name === 'up' && held
      if (name === 'down') held = step !== 0 || mouse[0] > 700
      if (name === 'up') held = false

      if (step === 0 && released) {
        if (tight >= 55 && tight <= 80) return setStep(1)
        say(t(tight < 55 ? 'garrot_loose' : 'garrot_tight'), true)
        tight = 0
        setMeter(0)
      } else if (step === 1 && held) {
        for (const p of clean) if (Math.hypot(p.x - mouse[0], p.y - mouse[1]) < 27) p.ok = true
        const done = clean.filter(p => p.ok).length / clean.length * 100
        setMeter(done)
        if (done === 100) setStep(2)
      } else if (step === 2 && name === 'down') {
        const [u, v] = mouse
        if (Math.abs(u - SPOT[0]) < 90 && Math.abs(v - vein(u)) < 12) {
          needle = [u, v]
          setStep(3)
        } else say(t(Math.abs(u - SPOT[0]) < 90 ? 'needle_miss' : 'needle_far'), true)
      }
    })
  }
}
