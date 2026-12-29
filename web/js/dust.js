'use strict'
// Relevé à la poudre, dessiné par-dessus la vraie surface filmée par le jeu.

screens.dust = {
  open(root, data) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root)

    const W = 560, H = 700                       // repère du relevé, centré à l'écran
    const cx = W / 2, cy = H / 2, RX = 180, RY = 225
    const art = dustedPrint(data.seed, data.level)
    const mask = layer(W, H), cloud = layer(W, H), mixed = layer(W, H)
    const cells = []
    for (let y = cy - RY; y < cy + RY; y += 20) for (let x = cx - RX; x < cx + RX; x += 20) {
      if (((x - cx) / RX) ** 2 + ((y - cy) / RY) ** 2 < 1) cells.push({ x, y, powder: 0 })
    }
    const next = random(data.seed + 5)
    let bubbles = Array.from({ length: 16 }, () => {
      const a = next() * 6.28, r = Math.sqrt(next())
      return { x: cx + Math.cos(a) * r * 175, y: cy + Math.sin(a) * r * 220, r: 12 + next() * 20 }
    })

    let step = 0, revealed = 0, excess = 0, view = [1, 0, 0], held = false, last = null, mouse = null, busy = false

    const meter = (key, bad) => `<div class="meter${bad ? ' bad' : ''}" data-m="${key}"><div><span>${t(key)}</span><span>0 %</span></div><i><b></b></i></div>`
    const setMeter = (key, value) => {
      const node = $(`[data-m=${key}]`, root)
      if (!node) return
      $('div span:last-child', node).textContent = Math.round(value) + ' %'
      $('b', node).style.width = value + '%'
    }

    function setStep(value) {
      step = value
      const name = ['dust', 'smooth', 'peel'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p>${step === 0 && !data.gloves ? `<p class="warn">${t('no_gloves')}</p>` : ''}`
      $('.tray', root).innerHTML = (step === 0 ? meter('revealed') : step === 1 ? meter('smoothed') : '') + meter('excess', true)
        + (step === 2 ? `<input type="text" maxlength="40" placeholder="${t('case')}" aria-label="${t('case')}" spellcheck="false"><button class="go">${t('peel')}</button>` : '')
        + `<button class="quit">${t('cancel')}</button>`
      setMeter('excess', excess)
      $('.quit', root).onclick = quit
      if (step === 1) {
        root.classList.add('film')
        call('film')
      }
      if (step === 2) $('.go', root).onclick = finish
    }

    async function finish() {
      if (busy) return
      busy = true
      $('.go', root).disabled = true
      const caseRef = $('input', root).value.trim()
      const { result, error } = await call('finish', 1 - Math.min(30, excess * .6) / 100, caseRef)
      if (root.isConnected) showSeals(root, result?.seals || [], error)
    }

    function brush(x, y) {
      if (step === 1) {
        bubbles = bubbles.filter(b => Math.hypot(b.x - x, b.y - y) > b.r + 24)
        setMeter('smoothed', (16 - bubbles.length) / 16 * 100)
        if (!bubbles.length) setStep(2)
        return
      }
      if (step !== 0) return

      const R = 62
      const soft = mask.createRadialGradient(x, y, 3, x, y, R)
      soft.addColorStop(0, '#ffffff38')
      soft.addColorStop(1, '#ffffff00')
      mask.fillStyle = soft
      mask.fillRect(x - R, y - R, R * 2, R * 2)
      for (let i = 0; i < 6; i++) {
        const a = Math.random() * 6.28, r = Math.random() * 66
        cloud.fillStyle = `rgba(222,222,214,${Math.random() * .2})`
        cloud.fillRect(x + Math.cos(a) * r, y + Math.sin(a) * r, 2, 2)
      }

      let covered = 0, clogged = 0, thick = 0
      for (const cell of cells) {
        const d = Math.hypot(cell.x - x, cell.y - y)
        if (d < 58) cell.powder += .13 * (1 - d / 68)
        if (d < 24) thick = Math.max(thick, cell.powder)
        covered += cell.powder >= .45
        clogged += cell.powder > 3.4
      }
      if (thick > 3.2) {
        const paste = cloud.createRadialGradient(x, y, 3, x, y, 42)
        paste.addColorStop(0, '#dcdcd41c')
        paste.addColorStop(1, '#dcdcd400')
        cloud.fillStyle = paste
        cloud.fillRect(x - 42, y - 42, 84, 84)
      }
      revealed = covered / cells.length * 100
      excess = Math.min(100, clogged / cells.length * 160)
      setMeter('revealed', revealed)
      setMeter('excess', excess)
      if (revealed >= 96) setStep(1)
    }

    /** Un mouvement rapide reste une ligne continue. */
    function stroke(x, y) {
      const from = last || [x, y]
      const steps = Math.max(1, Math.ceil(Math.hypot(x - from[0], y - from[1]) / 14))
      for (let i = 1; i <= steps; i++) brush(from[0] + (x - from[0]) * i / steps, from[1] + (y - from[1]) * i / steps)
      last = [x, y]
    }

    stage(canvas, (c, w, h) => {
      const k = Math.min((h - 40) / H, (w - 40) / W) * .9
      view = [k, (w - W * k) / 2, (h - H * k) / 2]

      mixed.globalCompositeOperation = 'source-over'
      mixed.clearRect(0, 0, W, H)
      mixed.drawImage(art, cx - PRINT_W / 2, cy - PRINT_H / 2)
      mixed.globalCompositeOperation = 'destination-in'
      mixed.drawImage(mask.canvas, 0, 0)

      c.translate(view[1], view[2])
      c.scale(k, k)
      c.drawImage(mixed.canvas, 0, 0)
      c.drawImage(cloud.canvas, 0, 0)

      if (step === 0) {
        c.strokeStyle = '#ffffff70'
        c.setLineDash([8, 10])
        c.lineWidth = 2
        c.beginPath()
        c.ellipse(cx, cy, RX + 12, RY + 12, 0, 0, 7)
        c.stroke()
        c.setLineDash([])
      } else {
        c.fillStyle = '#e6f1f526'
        c.strokeStyle = '#e6f1f5a0'
        c.lineWidth = 2
        c.fillRect(20, 40, W - 40, H - 80)
        c.strokeRect(20, 40, W - 40, H - 80)
        c.fillStyle = '#f4c51c'
        c.fillRect(W - 66, 40, 46, H - 80)
        for (const b of bubbles) {
          c.fillStyle = '#ffffff38'
          c.strokeStyle = '#ffffffc0'
          c.beginPath()
          c.ellipse(b.x, b.y, b.r * 1.2, b.r, .3, 0, 7)
          c.fill()
          c.stroke()
        }
      }

      if (!mouse || step > 1) return
      c.translate(mouse[0], mouse[1])
      if (step === 1 || data.brush) {
        // Le pinceau 3D du jeu suit déjà le curseur : un simple cercle suffit.
        c.strokeStyle = step === 1 ? '#fff' : '#ffffff80'
        c.lineWidth = 2.5
        c.beginPath()
        c.arc(0, 0, step === 1 ? 26 : 40, 0, 7)
        c.stroke()
        return
      }
      c.rotate(.6)
      c.fillStyle = '#16181b'
      c.beginPath()
      c.roundRect(-9, -340, 18, 235, 9)
      c.fill()
      c.fillStyle = '#b9bcc0'
      c.fillRect(-14, -118, 28, 40)
      for (let i = -14; i <= 14; i++) {
        c.strokeStyle = i % 3 ? '#d9d3c5' : '#a49b88'
        c.lineWidth = 2.2
        c.beginPath()
        c.moveTo(i * .8, -80)
        c.quadraticCurveTo(i * 2.3, -38, i * 2.9, 6 - Math.abs(i))
        c.stroke()
      }
    }, (name, x, y) => {
      if (name === 'leave') {
        mouse = null
        held = false
        last = null
        return
      }
      mouse = [(x - view[1]) / view[0], (y - view[2]) / view[0]]
      if (name === 'down') held = true
      if (name === 'up') held = false
      if (held) stroke(...mouse)
      else last = null
    })

    setStep(0)
  }
}
