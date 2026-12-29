'use strict'
// Prélèvement au coton-tige, dessiné par-dessus la vraie tache filmée par le jeu.

screens.swab = {
  open(root, data) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root)

    const W = 760, H = 620, cx = 330, cy = 320   // repère du geste, centré à l'écran
    const next = random(data.seed)
    const waves = [next() * 6, next() * 6, next() * 6]
    const edge = a => 118 * (1 + .13 * Math.sin(a * 3 + waves[0]) + .08 * Math.sin(a * 5 + waves[1]) + .05 * Math.sin(a * 9 + waves[2]))
    const inside = (x, y, margin = 0) => {
      const a = Math.atan2((y - cy) / .8, x - cx)
      return Math.hypot(x - cx, (y - cy) / .8) < edge(a) + margin
    }

    const stain = layer(W, H)
    {
      const shape = new Path2D()
      for (let i = 0; i <= 90; i++) {
        const a = i / 90 * Math.PI * 2, r = edge(a)
        shape[i ? 'lineTo' : 'moveTo'](cx + Math.cos(a) * r, cy + Math.sin(a) * r * .8)
      }
      const fill = stain.createRadialGradient(cx - 20, cy - 20, 10, cx, cy, 130)
      fill.addColorStop(0, '#5c0a0c')
      fill.addColorStop(.75, '#6f0e10')
      fill.addColorStop(1, '#430506')
      stain.fillStyle = fill
      stain.fill(shape)
      for (let i = 0; i < 26; i++) {
        const a = next() * 6.28, d = 140 + next() * 80, r = 1 + next() * 6
        stain.beginPath()
        stain.ellipse(cx + Math.cos(a) * d, cy + Math.sin(a) * d * .8, r * 1.5, r, a, 0, 7)
        stain.fill()
      }
      stain.strokeStyle = '#d98a8455'
      stain.lineWidth = 5
      stain.lineCap = 'round'
      stain.beginPath()
      stain.ellipse(cx - 18, cy - 12, 54, 34, -.2, 3.5, 4.9)
      stain.stroke()
    }
    const cells = []
    for (let y = cy - 140; y < cy + 140; y += 9) for (let x = cx - 160; x < cx + 160; x += 9) if (inside(x, y, -7)) cells.push({ x, y, ok: false })

    let step = 0, taken = 0, dirt = 0, view = [1, 0, 0], held = false, last = null, mouse = null, drop = 0, busy = false

    const meter = (key, bad) => `<div class="meter${bad ? ' bad' : ''}" data-m="${key}"><div><span>${t(key)}</span><span>0 %</span></div><i><b></b></i></div>`
    const setMeter = (key, value) => {
      const node = $(`[data-m=${key}]`, root)
      if (!node) return
      $('div span:last-child', node).textContent = Math.round(value) + ' %'
      $('b', node).style.width = value + '%'
    }

    function setStep(value) {
      step = value
      const name = ['swab_take', 'swab_rub', 'swab_tube', 'swab_label'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p>${step < 2 && !data.gloves ? `<p class="warn">${t('no_gloves')}</p>` : ''}`
      $('.tray', root).innerHTML = (step ? meter('taken') + meter('dirt', true) : '')
        + (step === 0 ? `<button class="go">${t('swab_take')}</button>` : '')
        + (step === 3 ? `<input type="text" maxlength="40" placeholder="${t('case')}" aria-label="${t('case')}" spellcheck="false"><button class="go">${t('swab_seal')}</button>` : '')
        + `<button class="quit">${t('cancel')}</button>`
      setMeter('taken', taken)
      setMeter('dirt', dirt)
      $('.quit', root).onclick = quit
      if (step === 0) $('.go', root).onclick = () => setStep(1)
      if (step === 3) $('.go', root).onclick = finish
    }

    async function finish() {
      if (busy) return
      busy = true
      $('.go', root).disabled = true
      const { result, error } = await call('finish', 1 - Math.min(30, dirt * .6) / 100, $('input', root).value.trim())
      if (root.isConnected) showSeals(root, result?.seals || [], error)
    }

    function rub(x, y) {
      const soft = stain.createRadialGradient(x, y, 2, x, y, 21)
      soft.addColorStop(0, '#000a')
      soft.addColorStop(1, '#0000')
      stain.globalCompositeOperation = 'destination-out'
      stain.fillStyle = soft
      stain.fillRect(x - 22, y - 22, 44, 44)
      if (!inside(x, y, 9)) dirt = Math.min(100, dirt + .55)

      let done = 0
      for (const cell of cells) {
        if (!cell.ok && Math.hypot(cell.x - x, cell.y - y) < 17) cell.ok = true
        done += cell.ok
      }
      taken = done / cells.length * 100
      if (taken >= 97) {
        taken = 100
        held = false
        return setStep(2)
      }
      setMeter('taken', taken)
      setMeter('dirt', dirt)
    }

    function stroke(x, y) {
      const from = last || [x, y]
      const steps = Math.max(1, Math.ceil(Math.hypot(x - from[0], y - from[1]) / 10))
      for (let i = 1; i <= steps && step === 1; i++) rub(from[0] + (x - from[0]) * i / steps, from[1] + (y - from[1]) * i / steps)
      last = [x, y]
    }

    const TUBE = [620, 170, 60, 280]
    const cotton = (c, x, y, turn) => {
      c.save()
      c.translate(x, y)
      c.rotate(turn)
      const stick = c.createLinearGradient(-4, 0, 4, 0)
      stick.addColorStop(0, '#fffdf5')
      stick.addColorStop(1, '#bdb7a6')
      c.fillStyle = stick
      c.fillRect(-3.5, -240, 7, 228)
      c.fillStyle = '#f7f5ee'
      c.beginPath()
      c.ellipse(0, -8, 9.5, 19, 0, 0, 7)
      c.fill()
      c.globalAlpha = Math.min(1, taken / 60)
      c.fillStyle = '#7e1013'
      c.beginPath()
      c.ellipse(0, -3, 9.5, 14, 0, 0, 7)
      c.fill()
      c.restore()
    }

    stage(canvas, (c, w, h) => {
      const k = Math.min((h - 60) / H, (w - 40) / W)
      view = [k, (w - W * k) / 2, (h - H * k) / 2 - 20]
      c.translate(view[1], view[2])
      c.scale(k, k)
      c.drawImage(stain.canvas, 0, 0)

      const [tx, ty, tw, th] = TUBE
      if (step === 3) drop = Math.min(1, drop + .05)
      if (step >= 2) {
        if (step === 3) cotton(c, tx + tw / 2, ty + 20 + drop * 225, 0)
        c.fillStyle = '#dfeef233'
        c.strokeStyle = '#e8f3f5'
        c.lineWidth = 2.5
        c.beginPath()
        c.roundRect(tx, ty, tw, th, [4, 4, 30, 30])
        c.fill()
        c.stroke()
        c.fillStyle = '#fffb'
        c.fillRect(tx + 8, ty + 14, 5, th - 55)
        if (drop === 1) {
          c.fillStyle = '#f6f6f3'
          c.fillRect(tx, ty + 80, tw, 92)
          c.fillStyle = '#c8372d'
          c.fillRect(tx, ty + 80, tw, 14)
          c.fillRect(tx - 5, ty - 22, tw + 10, 26)
        }
      }
      if (mouse && (step === 1 || step === 2)) cotton(c, mouse[0], mouse[1], step === 2 && mouse[0] > tx - 40 ? 0 : .55)
    }, (name, x, y) => {
      if (name === 'leave') {
        mouse = last = null
        held = false
        return
      }
      mouse = [(x - view[1]) / view[0], (y - view[2]) / view[0]]
      if (name === 'down') held = true
      if (name === 'up') held = false
      if (step === 1 && held) stroke(...mouse)
      else last = null
      if (step === 2 && name === 'down' && Math.abs(mouse[0] - TUBE[0] - 30) < 50 && mouse[1] > TUBE[1] - 60 && mouse[1] < TUBE[1] + TUBE[3]) setStep(3)
    })

    setStep(0)
  }
}
