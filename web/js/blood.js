'use strict'
// Mini-jeux du sang au labo SAPD : centrifugeuse, puis lecture des pics d'ADN.

const DYES = ['#5aa2ff', '#37e0a0', '#ffb347', '#d17bff']

/** Courbe d'un profil : un pic par marqueur, une bosse basse quand il est illisible. */
function dnaPlot(markers, color, edge) {
  const W = 1000, H = 200, id = 'pg' + color.slice(1)
  const bell = (x, at, width, height) => height * Math.exp(-((x - at) ** 2) / (2 * width * width))
  const peaks = [...markers].map((c, i) => ({ c, x: 50 + i * 100, h: c === '_' ? .13 : .58 + (c.charCodeAt(0) * 7 + i * 13) % 10 / 28 }))
  const path = height => {
    let d = ''
    for (let x = 0; x <= W; x += 8) d += (x ? 'L' : 'M') + x + ' ' + (H - 28 - height(x) * (H - 50)).toFixed(1)
    return d
  }
  return `<svg class="plot" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" aria-hidden="true"><defs><linearGradient id="${id}" x2="0" y2="1"><stop stop-color="${color}" stop-opacity=".95"/><stop offset="1" stop-color="${color}" stop-opacity=".12"/></linearGradient></defs>
    ${[.25, .5, .75].map(y => `<path d="M0 ${H * y}H${W}" stroke="#ffffff14"/>`).join('')}
    ${peaks.map((p, i) => `<path class="pk" style="--i:${i}" fill="url(#${id})" opacity="${p.c === '_' ? .4 : 1}" d="${path(x => bell(x, p.x, p.c === '_' ? 26 : 17, p.h))}L${W} ${H - 28}L0 ${H - 28}z"/>`).join('')}
    <path d="${path(x => peaks.reduce((top, p) => Math.max(top, bell(x, p.x, 34, p.h + .07)), .05 + .02 * Math.sin(x / 19)))}" fill="none" stroke="${edge}" stroke-width="2.5" vector-effect="non-scaling-stroke"/></svg>
    <ol class="axis">${peaks.map(p => `<li${p.c === '_' ? ' class="off"' : ''}>${p.c === '_' ? '–' : p.c}</li>`).join('')}</ol>`
}

const niceCode = code => code.slice(0, 3) + '-' + code.slice(3)

const bloodGames = {
  /** Jeu 1 : équilibrer le rotor, puis tenir la vitesse. next(erreurs) */
  spin({ panel, say }, next) {
    const canvas = panel('spin', `<button class="pri hold" id="gas" hidden>${t('spin_gas')}</button>`, `<div style="--s:128px">${ring(0, '0', t('rpm'), 'rpm')}</div>`)
    const HOLES = 12, taken = [1, 4, 7, 10]
    let mine = -1, weight = -1, phase = 0, speed = 0, angle = 0, gas = false, steady = 0, errors = 0
    let shake = 0, tooFast = false, before = 0, hover = -1, goal = 11.5, place = [0, 0, 1]

    const pedal = $('#gas')
    pedal.onpointerdown = event => {
      pedal.setPointerCapture(event.pointerId)
      gas = true
    }
    pedal.onpointerup = pedal.onpointercancel = pedal.onblur = () => { gas = false }

    const holeAngle = i => i / HOLES * Math.PI * 2 - Math.PI / 2
    const holeAt = (x, y) => {
      const [cx, cy, R] = place
      for (let i = 0; i < HOLES; i++) {
        if (Math.hypot(cx + Math.cos(holeAngle(i)) * R * .6 - x, cy + Math.sin(holeAngle(i)) * R * .6 - y) < R * .135) return i
      }
      return -1
    }

    stage(canvas, (c, w, h, time) => {
      const dt = Math.min(.05, time - (before || time))
      before = time
      if (phase === 2) {
        speed = Math.max(0, Math.min(16, speed + (gas ? 7 : -5) * dt))
        goal = 11.5 + Math.sin(time * .9) * 1.6
        if (Math.abs(speed - goal) < 1.35) steady += dt
        if (speed > 15.2 && !tooFast) {
          tooFast = true
          errors++
          say(t('spin_fast'), true)
        } else if (speed < 14) tooFast = false
        setRing('rpm', speed / 16 * 100, Math.round(speed * 1000).toLocaleString('fr-FR'))
        if (steady >= 4) {
          phase = 3
          pedal.hidden = true
          say(t('spin_done'))
          setTimeout(() => next(errors), 1300)
        }
      }
      if (phase === 3) speed = Math.max(0, speed - 9 * dt)
      angle += speed * dt * 2.4

      const R = Math.min(w, h) * .43, cy = h / 2
      const cx = w / 2 + (tooFast || time < shake ? Math.sin(time * 70) * 4 : 0)
      place = [w / 2, cy, R]
      const disc = (r, fill) => {
        c.fillStyle = fill
        c.beginPath()
        c.arc(0, 0, r, 0, 7)
        c.fill()
      }
      const arc = (from, to, color, width) => {
        const at = v => -3.93 + v / 16 * 4.71
        c.strokeStyle = color
        c.lineWidth = width
        c.beginPath()
        c.arc(0, 0, R * .95, at(from), at(to))
        c.stroke()
      }

      c.save()
      c.translate(cx, cy)
      let shade = c.createRadialGradient(-R * .3, -R * .4, R * .1, 0, 0, R * 1.05)
      shade.addColorStop(0, '#3a4250')
      shade.addColorStop(1, '#171b23')
      disc(R * .87, shade)
      arc(0, 16, '#262c37', R * .055)
      if (phase >= 2) {
        arc(goal - 1.35, goal + 1.35, '#4cc3ff', R * .055)
        arc(15.2, 16, '#ff7a6b', R * .055)
        arc(speed - .07, speed + .07, '#fff', R * .12)
      }

      c.save()
      c.rotate(angle)
      shade = c.createLinearGradient(-R, -R, R, R)
      shade.addColorStop(0, '#aeb7c4')
      shade.addColorStop(.5, '#6b7584')
      shade.addColorStop(1, '#434b58')
      disc(R * .79, shade)
      const blur = Math.min(1, speed / 7)
      for (let i = 0; i < HOLES; i++) {
        const a = holeAngle(i), x = Math.cos(a) * R * .6, y = Math.sin(a) * R * .6, r = R * .105
        const tube = taken.includes(i) ? '#d9dee6' : i === mine ? '#d8283c' : i === weight ? '#f4c51c' : null
        c.fillStyle = '#12161d'
        c.beginPath()
        c.arc(x, y, r, 0, 7)
        c.fill()
        if (!tube) {
          if (hover === i && phase < 2) {
            c.strokeStyle = '#fff'
            c.lineWidth = 3
            c.stroke()
          }
          continue
        }
        c.fillStyle = tube
        c.beginPath()
        c.arc(x, y, r * .82, 0, 7)
        c.fill()
        c.fillStyle = '#fff9'
        c.beginPath()
        c.arc(x - r * .3, y - r * .32, r * .17, 0, 7)
        c.fill()
        if (blur > .1) {
          c.strokeStyle = tube
          c.globalAlpha = blur * .38
          c.lineWidth = r * 1.5
          c.beginPath()
          c.arc(0, 0, R * .6, a - blur * .9, a)
          c.stroke()
          c.globalAlpha = 1
        }
      }
      shade = c.createRadialGradient(-R * .05, -R * .06, 2, 0, 0, R * .2)
      shade.addColorStop(0, '#f2f5f9')
      shade.addColorStop(1, '#727c8b')
      disc(R * .17, shade)
      c.restore()

      if (phase >= 2) {
        c.strokeStyle = '#fff'
        c.lineWidth = 6
        c.beginPath()
        c.arc(0, 0, R * .24, -Math.PI / 2, -Math.PI / 2 + Math.min(1, steady / 4) * Math.PI * 2)
        c.stroke()
      }
      c.restore()
    }, (name, x, y) => {
      if (phase > 1) return
      hover = holeAt(x, y)
      if (name !== 'down' || hover < 0) return
      if (taken.includes(hover) || hover === mine) return say(t('spin_taken'), true)
      if (phase === 0) {
        mine = hover
        phase = 1
        return say(t('spin_placed'))
      }
      if (hover !== (mine + HOLES / 2) % HOLES) {
        errors++
        shake = before + .35
        return say(t('spin_unbalanced'), true)
      }
      weight = hover
      phase = 2
      $('.do h3').textContent = t('spin_hold_title')
      $('.do p').textContent = t('spin_hold_text')
      pedal.hidden = false
      say('')
    })
  },

  /** Jeu 2 : capturer les vrais pics, ignorer les artefacts. next(marqueurs perdus) */
  peaks({ panel, say }, job, next) {
    const canvas = panel('peaks', `<button class="pri hold" id="cap">${t('peaks_start')}</button><p>${t('peaks_key')}</p>`, `<div style="--s:116px">${ring(0, '0', t('of', job.need), 'pk')}</div>`)
    const SPEED = 130, chance = random(job.seed * 31), waves = []
    let started = 0, now = 0, flash = null, wrong = 0, over = false, waiting = false

    ;[...job.mask].forEach((c, i) => {
      const at = 2.4 + i * 1.45, color = DYES[i % 4]
      if (c === '_') return waves.push({ at, i, h: .2 + chance() * .08, w: 34, color })
      waves.push({ at, i, h: .62 + chance() * .3, w: 7, real: true, color })
      if (i % 3 === 1) waves.push({ at: at - .42, h: .2, w: 6, color })
    })
    const real = waves.filter(p => p.real), end = 2.4 + 9 * 1.45 + 1.4

    job.press = () => {
      if (over) return
      if (!started && !waiting) {
        waiting = true
        $('#cap').textContent = t('peaks_catch')
        return say('')
      }
      const hit = real.find(p => !p.ok && Math.abs(p.at - now) < .2)
      if (hit) {
        hit.ok = true
        const count = real.filter(p => p.ok).length
        setRing('pk', count / job.need * 100, String(count))
        say(t('peaks_read', hit.i + 1))
      } else {
        wrong++
        say(t('peaks_wrong'), true)
      }
      flash = { time: now, color: hit ? hit.color : '#ff7a6b' }
    }
    $('#cap').onpointerdown = job.press

    stage(canvas, (c, w, h, time) => {
      if (waiting && !started) started = time
      now = started ? time - started : 0
      const line = w * .34, base = h * .78, top = h * .1, height = base - top

      c.strokeStyle = '#1f2530'
      c.lineWidth = 1
      for (let i = 0; i <= 5; i++) {
        c.beginPath()
        c.moveTo(0, base - height * i / 5)
        c.lineTo(w, base - height * i / 5)
        c.stroke()
      }
      for (const p of waves) {
        const x = line + (p.at - now) * SPEED
        if (x < -140 || x > w + 140) continue
        const missed = p.real && !p.ok && p.at < now - .2
        c.beginPath()
        c.moveTo(x - p.w * 4, base)
        for (let d = -p.w * 4; d <= p.w * 4; d += 1.5) c.lineTo(x + d, base - height * p.h * Math.exp(-d * d / (2 * p.w * p.w)))
        const fill = c.createLinearGradient(0, base - height * p.h, 0, base)
        fill.addColorStop(0, p.color + (p.ok ? 'ff' : '99'))
        fill.addColorStop(1, p.color + (p.ok ? '66' : '10'))
        c.globalAlpha = missed ? .25 : 1
        c.fillStyle = fill
        c.fill()
        c.strokeStyle = p.color
        c.lineWidth = 2.5
        c.shadowColor = p.color
        c.shadowBlur = p.ok ? 22 : 10
        c.stroke()
        c.shadowBlur = 0
        c.globalAlpha = 1
      }
      c.strokeStyle = '#8d96a5'
      c.lineWidth = 2
      c.beginPath()
      for (let x = 0; x <= w; x += 3) {
        const u = x + now * SPEED, y = base - 2 - Math.abs(Math.sin(u * .21) * Math.sin(u * .047 + 1)) * 5
        x ? c.lineTo(x, y) : c.moveTo(x, y)
      }
      c.stroke()

      const lit = flash && now - flash.time < .25
      c.fillStyle = lit ? flash.color + '55' : '#ffffff14'
      c.fillRect(line - SPEED * .2, top - 10, SPEED * .4, height + 10)
      c.fillStyle = lit ? flash.color : '#fff'
      c.fillRect(line - 1.5, top - 10, 3, height + 24)

      const size = Math.min(52, (w - 40) / 10)
      c.font = '700 20px Manrope,"Segoe UI",sans-serif'
      c.textAlign = 'center'
      for (let i = 0; i < 10; i++) {
        const ok = real.some(p => p.i === i && p.ok), x = w / 2 + (i - 5) * size
        c.fillStyle = ok ? DYES[i % 4] : '#ffffff14'
        c.beginPath()
        c.roundRect(x + 2, h * .86, size - 4, h * .09, 8)
        c.fill()
        c.fillStyle = ok ? '#0d1016' : '#7f8ba6'
        c.fillText(i + 1, x + size / 2, h * .905 + 7)
      }

      if (now > end && !over) {
        over = true
        next(real.filter(p => !p.ok).length, wrong)
      }
    })
  }
}
