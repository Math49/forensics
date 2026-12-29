'use strict'
// Test des résidus de tir : on tapote la poudre sur la main, elle bleuit au contact des résidus.

screens.residue = {
  open(root) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root)

    const R = 74                                 // rayon couvert par une tape
    const REACTION = 4500                        // le serveur refuse un geste plus court
    const hand = drawHand()
    const powder = layer(HAND_W, HAND_H), blue = layer(HAND_W, HAND_H), shown = layer(HAND_W, HAND_H)
    const opened = performance.now()

    const spots = []
    for (let y = 100; y <= 620; y += 34) for (let x = 100; x <= 560; x += 34) if (hand.covers(x, y)) spots.push({ x, y, ok: false })

    let step = 0, view = [1, 0, 0], mouse = null, held = false, before = 0
    let tapped = -9, next = 0, dust = [], positive = false, spread = 0

    function setStep(value) {
      step = value
      const name = ['pad', 'reading'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p>`
      $('.tray', root).innerHTML = (step === 0 ? `<div class="meter"><div><span>${t('pad_meter')}</span><span>0 %</span></div><i><b></b></i></div>` : '') + `<button class="quit">${t('cancel')}</button>`
      $('.quit', root).onclick = quit
    }

    async function read() {
      const { result, error } = await call('finish')
      if (!root.isConnected) return
      if (!result) return showSeals(root, [], error || t('nothing'))
      positive = result.positive
      setTimeout(() => {
        if (!root.isConnected) return
        $('.say', root).innerHTML = `<h2 class="${positive ? 'blue' : ''}">${t(positive ? 'positive' : 'negative')}</h2><p>${t(positive ? 'positive_text' : 'negative_text')}</p>`
        $('.quit', root).textContent = t('close')
      }, positive ? 2600 : 1500)
    }

    /** Une tape : un nuage dense au centre, des grains épars au bord. */
    function tap(time) {
      const [x, y] = mouse
      tapped = time
      next = time + .2
      for (const [c, color] of [[powder, '246,244,237'], [blue, '24,84,226']]) {
        const soft = c.createRadialGradient(x, y, 4, x, y, R)
        soft.addColorStop(0, `rgba(${color},.34)`)
        soft.addColorStop(.65, `rgba(${color},.2)`)
        soft.addColorStop(1, `rgba(${color},0)`)
        c.fillStyle = soft
        c.fillRect(x - R, y - R, R * 2, R * 2)
      }
      for (let i = 0; i < 520; i++) {
        const a = Math.random() * 6.2832, d = Math.random() ** .62 * R * 1.08, size = .6 + Math.random() * 1.9, alpha = .25 + Math.random() * .6
        const u = x + Math.cos(a) * d, v = y + Math.sin(a) * d
        powder.fillStyle = `rgba(255,253,247,${alpha})`
        powder.fillRect(u, v, size, size)
        blue.fillStyle = i % 3 ? `rgba(20,66,208,${alpha})` : `rgba(86,150,255,${alpha})`
        blue.fillRect(u, v, size, size)
      }
      for (let i = 0; i < 26; i++) {
        const a = Math.random() * 6.2832, speed = 30 + Math.random() * 110
        dust.push({ x: x + Math.cos(a) * 40, y: y + Math.sin(a) * 40, u: Math.cos(a) * speed, v: Math.sin(a) * speed - 40, r: 1 + Math.random() * 2.4, life: 1 })
      }

      for (const p of spots) if (Math.hypot(p.x - x, p.y - y) < R - 8) p.ok = true
      const done = spots.filter(p => p.ok).length / spots.length * 100
      $('.meter span:last-child', root).textContent = Math.round(done) + ' %'
      $('.meter b', root).style.width = done + '%'
      if (done === 100) {
        setStep(1)
        setTimeout(() => root.isConnected && read(), Math.max(1300, REACTION - (performance.now() - opened)))
      }
    }

    /** Gros pinceau à poudre, qui s'écrase au moment de la tape */
    function brush(c, time) {
      const press = Math.max(0, 1 - (time - tapped) / .16)
      c.save()
      c.translate(mouse[0], mouse[1])
      c.rotate(-.62)
      c.translate(0, 16 * (1 - press) - 30)
      c.shadowColor = '#0008'
      c.shadowBlur = 20 - press * 12
      c.shadowOffsetX = c.shadowOffsetY = 6 + (1 - press) * 14

      const wood = c.createLinearGradient(-13, 0, 13, 0)
      wood.addColorStop(0, '#3a2115')
      wood.addColorStop(.35, '#8a5636')
      wood.addColorStop(1, '#2c180f')
      c.fillStyle = wood
      c.beginPath()
      c.moveTo(-13, 128)
      c.bezierCurveTo(-17, 190, -9, 250, -7, 330)
      c.quadraticCurveTo(0, 344, 7, 330)
      c.bezierCurveTo(9, 250, 17, 190, 13, 128)
      c.fill()

      const wide = 50 + press * 9, tip = -8 + press * 12
      const hair = c.createLinearGradient(-wide, 0, wide, 0)
      hair.addColorStop(0, '#6d5a48')
      hair.addColorStop(.4, '#cdb798')
      hair.addColorStop(1, '#5d4b3b')
      c.fillStyle = hair
      c.beginPath()
      c.moveTo(-17, 104)
      c.bezierCurveTo(-36, 70, -wide - 4, 40, -wide, 16)
      c.bezierCurveTo(-wide + 6, tip - 4, -20, tip - 12, 0, tip - 12)
      c.bezierCurveTo(20, tip - 12, wide - 6, tip - 4, wide, 16)
      c.bezierCurveTo(wide + 4, 40, 36, 70, 17, 104)
      c.fill()
      c.shadowColor = 'transparent'
      c.lineWidth = 1.3
      for (let i = -15; i <= 15; i++) {
        const u = i / 15
        c.strokeStyle = i % 3 ? '#f3e4c93d' : '#3c2c1f55'
        c.beginPath()
        c.moveTo(u * 15, 102)
        c.quadraticCurveTo(u * (wide - 8), 60, u * (wide - 2), 14 + u * u * 8 - (1 - u * u) * (18 - press * 10))
        c.stroke()
      }
      // Poudre accrochée au bout des poils
      const white = c.createLinearGradient(0, tip - 12, 0, 44)
      white.addColorStop(0, '#fffdf6e6')
      white.addColorStop(1, '#fffdf600')
      c.fillStyle = white
      c.beginPath()
      c.ellipse(0, 18, wide - 2, 32, 0, 0, 7)
      c.fill()

      const metal = c.createLinearGradient(-18, 0, 18, 0)
      metal.addColorStop(0, '#6b7078')
      metal.addColorStop(.35, '#f0f2f4')
      metal.addColorStop(1, '#5a5f67')
      c.fillStyle = metal
      c.beginPath()
      c.roundRect(-18, 98, 36, 36, 4)
      c.fill()
      c.restore()
    }

    // Les résidus ne sont pas répartis également : dense près du pouce et de l'index, par taches ailleurs.
    const patches = layer(HAND_W, HAND_H)
    for (let i = 0; i < 190; i++) {
      const near = i < 45
      const x = near ? 425 + (Math.random() - .5) * 210 : 110 + Math.random() * 450
      const y = near ? 340 + (Math.random() - .5) * 330 : 90 + Math.random() * 530
      const r = (near ? 14 : 4) + Math.random() * (near ? 62 : 16), spot = patches.createRadialGradient(x, y, 0, x, y, r)
      spot.addColorStop(0, `rgba(0,0,0,${near ? .95 : .85})`)
      spot.addColorStop(1, '#0000')
      patches.fillStyle = spot
      patches.fillRect(x - r, y - r, r * 2, r * 2)
    }

    setStep(0)
    stage(canvas, (c, w, h, time) => {
      const dt = Math.min(.05, time - (before || time))
      before = time
      const k = Math.min(w / HAND_W, (h - 70) / (HAND_H - 60))
      view = [k, (w - HAND_W * k) / 2, 0]

      // Le décor s'assombrit autour de la main.
      const dim = c.createRadialGradient(w / 2, h / 2, h * .2, w / 2, h / 2, Math.max(w, h) * .62)
      dim.addColorStop(0, '#070a10d0')
      dim.addColorStop(1, '#070a1066')
      c.fillStyle = dim
      c.fillRect(0, 0, w, h)

      if (step === 0 && held && mouse && time >= next) tap(time)

      const rise = Math.max(0, 1 - (performance.now() - opened) / 450) ** 3
      c.translate(view[1], view[2] + rise * h)
      c.scale(k, k)
      c.drawImage(hand.canvas, 0, 0)

      shown.globalCompositeOperation = 'source-over'
      shown.clearRect(0, 0, HAND_W, HAND_H)
      if (positive && spread < 1) spread = Math.min(1, spread + dt / 2.4)
      if (spread) {
        // Le bleu part du creux entre le pouce et l'index, là où l'arme crache ses résidus.
        const reach = 60 + spread * 640
        const from = shown.createRadialGradient(430, 400, reach * .45, 430, 400, reach)
        from.addColorStop(0, '#000')
        from.addColorStop(1, '#0000')
        shown.fillStyle = from
        shown.fillRect(0, 0, HAND_W, HAND_H)
        shown.globalCompositeOperation = 'destination-in'
        shown.drawImage(patches.canvas, 0, 0)
        shown.globalCompositeOperation = 'source-in'
        shown.drawImage(blue.canvas, 0, 0)
        shown.globalCompositeOperation = 'destination-over'
      }
      shown.drawImage(powder.canvas, 0, 0)
      shown.globalCompositeOperation = 'destination-in'
      shown.drawImage(hand.canvas, 0, 0)
      shown.globalCompositeOperation = 'source-atop'
      shown.drawImage(hand.shadow, 0, 0)
      c.drawImage(shown.canvas, 0, 0)

      if (step === 0) {
        c.fillStyle = '#ffffff9c'
        for (const p of spots) {
          if (p.ok) continue
          c.beginPath()
          c.arc(p.x, p.y, 2.6, 0, 7)
          c.fill()
        }
      }

      if (step === 0 && mouse) brush(c, time)
      dust = dust.filter(p => (p.life -= dt * 1.3) > 0)
      for (const p of dust) {
        p.x += p.u * dt
        p.y += p.v * dt
        p.v += 150 * dt
        c.fillStyle = `rgba(250,248,240,${p.life * .8})`
        c.fillRect(p.x, p.y, p.r, p.r)
      }
    }, (name, x, y) => {
      if (name === 'leave') {
        mouse = null
        held = false
        return
      }
      mouse = [(x - view[1]) / view[0], (y - view[2]) / view[0]]
      if (name === 'down') {
        held = true
        if (step === 0) tap(performance.now() / 1000)
      }
      if (name === 'up') held = false
    })
  }
}
