'use strict'
// Douilles : ramassage sur la scène, puis lecture de la gravure au microscope.

screens.casings = {
  open(root) {
    root.className = 'dust'
    root.innerHTML = '<canvas></canvas><div class="say" aria-live="polite"></div><div class="tray"></div>'
    const canvas = $('canvas', root)
    let step = 0, flash = 0, mouse = null, held = 0, busy = false

    function setStep(value) {
      step = value
      const name = ['shoot', 'bag', 'bag_label'][step]
      $('.say', root).innerHTML = `<h2>${t(name + '_title')}</h2><p>${t(name + '_text')}</p>`
      $('.tray', root).innerHTML = (step === 0 ? `<button class="go">${t('shoot')}</button>` : '')
        + (step === 2 ? `<input type="text" maxlength="40" placeholder="${t('case')}" aria-label="${t('case')}" spellcheck="false"><button class="go">${t('bag_seal')}</button>` : '')
        + `<button class="quit">${t('cancel')}</button>`
      $('.quit', root).onclick = quit
      if (step === 0) $('.go', root).onclick = shoot
      if (step === 2) $('.go', root).onclick = finish
    }

    function shoot() {
      if (flash) return
      flash = performance.now() / 1000
      call('photo')
      setTimeout(() => { if (root.isConnected) setStep(1) }, 650)
    }

    async function finish() {
      if (busy) return
      busy = true
      $('.go', root).disabled = true
      const { result, error } = await call('finish', $('input', root).value.trim())
      if (root.isConnected) showSeals(root, result?.seals || [], error)
    }

    setStep(0)
    stage(canvas, (c, w, h, time) => {
      const cx = w / 2, cy = h / 2 - 20, side = Math.min(w, h) * .3
      if (step === 0) {
        // Viseur
        c.fillStyle = '#0006'
        c.beginPath()
        c.rect(0, 0, w, h)
        c.rect(cx + side * 1.4, cy - side, -side * 2.8, side * 2)
        c.fill()
        c.strokeStyle = '#fff'
        c.lineWidth = 3
        for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
          c.beginPath()
          c.moveTo(cx + x * side * 1.4, cy + y * (side - 34))
          c.lineTo(cx + x * side * 1.4, cy + y * side)
          c.lineTo(cx + x * (side * 1.4 - 34), cy + y * side)
          c.stroke()
        }
      }
      if (step < 2) {
        // Cavalier numéroté
        const x = cx + side * .62, y = cy + side * .5, s = side * .34
        c.fillStyle = '#c79a00'
        c.beginPath()
        c.moveTo(x + s, y - s)
        c.lineTo(x + s * 1.22, y + s * .1)
        c.lineTo(x + s, y + s * .2)
        c.fill()
        c.fillStyle = '#ffcf1f'
        c.beginPath()
        c.moveTo(x, y - s)
        c.lineTo(x + s, y - s)
        c.lineTo(x + s * 1.04, y + s * .2)
        c.lineTo(x - s * .04, y + s * .2)
        c.fill()
        c.fillStyle = '#17191d'
        c.font = `800 ${s * .9}px Manrope,"Segoe UI",sans-serif`
        c.textAlign = 'center'
        c.fillText('1', x + s / 2, y - s * .08)
      }
      if (step) {
        const at = step === 1 ? mouse : [cx, cy]
        if (at) {
          if (step === 2) held = Math.min(1, held + .06)
          const s = side * .5
          c.save()
          c.translate(at[0], at[1])
          c.fillStyle = '#dcebf23d'
          c.strokeStyle = '#f2f8fa'
          c.lineWidth = 2.5
          c.beginPath()
          c.roundRect(-s, -s * 1.1, s * 2, s * 2.2, 8)
          c.fill()
          c.stroke()
          c.fillStyle = '#c8372d'
          c.fillRect(-s, -s * 1.1, s * 2, s * .2)
          c.fillStyle = '#f6f6f3e6'
          c.fillRect(-s * .8, -s * .72, s * 1.6, s * .56)
          c.fillStyle = '#8b929c'
          for (const y of [-.58, -.42, -.28]) c.fillRect(-s * .68, s * y, s * (y === -.28 ? .7 : 1.3), 3)
          if (held) {
            for (let i = 0; i < 5; i++) {
              const angle = i * 2.3 + 1, brass = c.createLinearGradient(0, -7, 0, 7)
              brass.addColorStop(0, '#f8dc94')
              brass.addColorStop(1, '#8c6320')
              c.save()
              c.translate(Math.cos(i * 1.9) * s * .45, s * (.05 + held * .5 + Math.sin(i * 2.6) * .16))
              c.rotate(angle)
              c.fillStyle = brass
              c.fillRect(-15, -6, 30, 12)
              c.fillRect(-18, -7, 4, 14)
              c.restore()
            }
          }
          c.restore()
        }
      }
      const light = flash ? 1 - (time - flash) / .6 : 0
      if (light > 0) {
        c.fillStyle = `rgba(255,255,255,${light})`
        c.fillRect(0, 0, w, h)
      }
    }, (name, x, y, w, h) => {
      mouse = name === 'leave' ? null : [x, y]
      if (step === 1 && name === 'down') {
        const reach = Math.min(w, h) * .2
        if (Math.hypot(x - w / 2, y - h / 2 + 20) < reach) setStep(2)
      }
    })
  }
}

/** Même règle que le serveur : O et 0, I et 1 se confondent sur le métal. */
const plainSerial = text => String(text).toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/O/g, '0').replace(/I/g, '1')

const SIDE = 600

/** Culot de la douille, éclairé depuis un angle donné */
function drawCasing(c, engraving, angle, contrast) {
  const light = [Math.cos(angle), Math.sin(angle)], mid = SIDE / 2
  const metal = (r, from, to, stops) => {
    const fill = c.createLinearGradient(mid + light[0] * r, mid + light[1] * r, mid - light[0] * r, mid - light[1] * r)
    stops.forEach((color, i) => fill.addColorStop(i / (stops.length - 1), color))
    c.fillStyle = fill
    c.beginPath()
    c.arc(mid, mid, r, from, to)
    c.fill()
  }
  const curved = (text, radius, middle, spread, dx, dy) => [...text].forEach((letter, i) => {
    const a = middle + (i - (text.length - 1) / 2) * spread
    c.save()
    c.translate(mid + Math.cos(a) * radius + dx, mid + Math.sin(a) * radius + dy)
    c.rotate(a + Math.PI / 2)
    c.fillText(letter, 0, 0)
    c.restore()
  })

  c.clearRect(0, 0, SIDE, SIDE)
  metal(285, 0, 7, ['#ffe9ae', '#c8973f', '#5a3b12'])
  c.strokeStyle = '#3d280b'
  c.lineWidth = 7
  c.beginPath()
  c.arc(mid, mid, 262, 0, 7)
  c.stroke()
  c.strokeStyle = '#fff'
  c.lineWidth = 1
  for (let i = 0; i < 46; i++) {
    c.globalAlpha = .05 + .07 * (i % 3)
    c.beginPath()
    c.arc(mid + Math.sin(i * 9) * 5, mid + Math.cos(i * 7) * 5, 110 + i * 3.2, i * 1.3, i * 1.3 + 1.1)
    c.stroke()
  }

  c.textAlign = 'center'
  c.textBaseline = 'middle'
  c.font = '700 50px "Barlow Condensed","Arial Narrow",Arial,sans-serif'
  c.globalAlpha = contrast
  const serial = engraving.serial || '', spread = Math.min(.24, 3.7 / Math.max(1, serial.length))
  for (const [text, middle, step] of [[serial, -Math.PI / 2, spread], [engraving.caliber || '', Math.PI / 2, .22]]) {
    const letters = middle > 0 ? [...text].join('') : text
    for (const [offset, color] of [[-2.5, '#ffeec0'], [0, '#3a2508']]) {
      c.fillStyle = color
      curved(letters, 192, middle, step, light[0] * offset, light[1] * offset)
    }
  }

  if (!engraving.serial) {
    // Coups de lime à la place du numéro
    const next = random(engraving.seed || 5)
    for (let i = 0; i < 120; i++) {
      const a = -Math.PI / 2 + (next() - .5) * 2.7, r = 168 + next() * 48, turn = a + Math.PI / 2 + (next() - .5) * .5, half = 10 + next() * 18
      const x = mid + Math.cos(a) * r, y = mid + Math.sin(a) * r
      c.strokeStyle = next() < .5 ? '#fff0c4' : '#4a3010'
      c.lineWidth = 1 + next() * 2.5
      c.beginPath()
      c.moveTo(x - Math.cos(turn) * half, y - Math.sin(turn) * half)
      c.lineTo(x + Math.cos(turn) * half, y + Math.sin(turn) * half)
      c.stroke()
    }
  }
  c.globalAlpha = 1

  c.strokeStyle = '#3d280b'
  c.lineWidth = 6
  metal(108, 0, 7, ['#f3f0ea', '#77716a'])
  c.stroke()
  const pit = c.createRadialGradient(mid + 12 - light[0] * 10, mid - 8 - light[1] * 10, 4, mid + 12, mid - 8, 34)
  pit.addColorStop(0, '#24211d')
  pit.addColorStop(1, '#8d867d')
  c.fillStyle = pit
  c.beginPath()
  c.ellipse(mid + 12, mid - 8, 34, 30, .4, 0, 7)
  c.fill()
}

/** Vue ronde du microscope. « blur » va de 0, net, à 1. */
function drawLens(c, w, h, source, small, blur, overlay) {
  const size = Math.min(w, h) * .94, detail = Math.max(16, Math.round(SIDE / (1 + blur * 24)))
  small.clearRect(0, 0, SIDE, SIDE)
  small.imageSmoothingQuality = 'high'
  small.drawImage(source, 0, 0, detail, detail)
  c.save()
  c.beginPath()
  c.arc(w / 2, h / 2, size / 2, 0, 7)
  c.fillStyle = '#05070a'
  c.fill()
  c.clip()
  c.imageSmoothingQuality = 'high'
  c.drawImage(small.canvas, 0, 0, detail, detail, w / 2 - size * .47, h / 2 - size * .47, size * .94, size * .94)
  overlay?.(size)
  c.restore()
  c.strokeStyle = '#343b47'
  c.lineWidth = 10
  c.beginPath()
  c.arc(w / 2, h / 2, size / 2, 0, 7)
  c.stroke()
}

/** Régler la netteté et l'éclairage, puis recopier le numéro. next(réponse), faux pour un numéro limé */
function microscope({ panel, say }, job, next) {
  const chance = random(job.seed * 17 + 3)
  const sharp = 30 + chance() * 55, best = chance() * 360
  let focus = sharp > 58 ? 6 : 94, light = (best + 150) % 360, seenFocus = focus, seenLight = light, done = false
  const canvas = panel('focus', `<label for="fz">${t('sharpness')}<input type="range" id="fz" min="0" max="100" value="${focus}"></label>
    <label for="li">${t('lighting')}<input type="range" id="li" min="0" max="360" value="${light}"></label>
    <label for="sn">${t('serial')}<input type="text" id="sn" autocomplete="off" spellcheck="false" maxlength="24"></label>
    <button class="pri" id="okc">${t('validate')}</button><button class="sec" id="noc">${t('filed')}</button>`,
  `<div style="--s:116px">${ring(0, '0 %', t('sharpness'), 'fo')}</div>`)
  canvas.style.cursor = 'default'

  const source = layer(SIDE, SIDE), small = layer(SIDE, SIDE)
  const end = answer => {
    if (done) return
    done = true
    say(t('serial_read'))
    setTimeout(() => next(answer), 700)
  }
  const check = () => {
    if (job.serial && plainSerial($('#sn').value) === plainSerial(job.serial)) return end($('#sn').value.trim())
    say(t('serial_wrong'), true)
  }
  $('#fz').oninput = event => { focus = +event.target.value }
  $('#li').oninput = event => { light = +event.target.value }
  $('#okc').onclick = check
  $('#sn').onkeydown = event => { if (event.key === 'Enter') check() }
  $('#noc').onclick = () => job.serial ? say(t('not_filed'), true) : end(false)

  stage(canvas, (c, w, h) => {
    seenFocus += (focus - seenFocus) * .15
    seenLight += (light - seenLight) * .15
    const blur = Math.min(1, Math.abs(seenFocus - sharp) / 68)
    setRing('fo', 100 - blur * 100, Math.round(100 - blur * 100) + ' %')
    drawCasing(source, job, seenLight * Math.PI / 180, .1 + .9 * Math.max(0, Math.cos((seenLight - best) * Math.PI / 180)))
    drawLens(c, w, h, source.canvas, small, blur, size => {
      c.strokeStyle = '#0009'
      c.lineWidth = 1.5
      c.beginPath()
      c.moveTo(w / 2, h / 2 - size / 2)
      c.lineTo(w / 2, h / 2 + size / 2)
      c.moveTo(w / 2 - size / 2, h / 2)
      c.lineTo(w / 2 + size / 2, h / 2)
      c.stroke()
    })
  })
}

/** Attente du rapport : la douille tourne sous un trait de lecture */
function casingScan(canvas) {
  const source = layer(SIDE, SIDE), small = layer(SIDE, SIDE)
  stage(canvas, (c, w, h, time) => {
    drawCasing(source, {}, time * 1.4, 0)
    drawLens(c, w, h, source.canvas, small, 0, size => {
      c.fillStyle = '#ff9a4d'
      c.fillRect(w / 2 - size / 2, h / 2 + Math.sin(time * 1.6) * size * .46, size, 3)
    })
  })
}
