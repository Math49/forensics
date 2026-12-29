'use strict'
// Empreintes dessinées. Chaque point caractéristique crée une fin de crête ou une bifurcation.

const PRINT_W = 360
const PRINT_H = 450
const POINTS = [[118, 120], [232, 104], [82, 214], [280, 196], [142, 318], [246, 300], [190, 382], [188, 78]]
const printCache = new Map()

/** Positions des 8 points, différentes d'un scellé à l'autre et jamais collées. */
function minutiae(seed) {
  const next = random(seed * 97 + 3)
  const placed = []
  for (const [x, y] of POINTS) {
    let spot
    for (let i = 0; i < 40; i++) {
      spot = [x + (next() - .5) * 74, y + (next() - .5) * 74]
      const inside = ((spot[0] - 180) / 145) ** 2 + ((spot[1] - 225) / 188) ** 2 < 1
      if (inside && placed.every(p => Math.hypot(p[0] - spot[0], p[1] - spot[1]) > 46)) break
    }
    placed.push(spot)
  }
  // L'ordre change aussi : les points à trouver ne sont pas toujours en haut.
  return placed.map(p => [next(), p]).sort((a, b) => a[0] - b[0]).map(p => p[1])
}

function ridges(seed, color = '#10131a') {
  const key = seed + color
  if (printCache.has(key)) return printCache.get(key)
  if (printCache.size > 24) printCache.clear()

  const context = layer(PRINT_W, PRINT_H)
  const image = context.createImageData(PRINT_W, PRINT_H)
  const rgb = parseInt(color.slice(1), 16)
  const points = minutiae(seed)
  const phase = seed * 1.7

  for (let y = 0; y < PRINT_H; y++) for (let x = 0; x < PRINT_W; x++) {
    const edge = ((x - PRINT_W / 2) / 168) ** 2 + ((y - PRINT_H / 2) / 214) ** 2
    if (edge > 1) continue
    const dx = x - 180 - 14 * Math.sin(y / 70 + phase)
    const rise = y - 200 - seed % 3 * 14
    const dy = rise * (rise > 0 ? .7 : .98) + 10 * Math.sin(x / 58 + phase * 2)
    let wave = Math.hypot(dx, dy) * .6
    points.forEach(([a, b], i) => { wave += (i % 2 ? 1 : -1) * Math.atan2(y - b, x - a) })

    const at = (y * PRINT_W + x) * 4
    image.data[at] = rgb >> 16
    image.data[at + 1] = rgb >> 8 & 255
    image.data[at + 2] = rgb & 255
    image.data[at + 3] = 255 * Math.max(0, Math.min(1, Math.cos(wave) * 1.7 + .45)) * Math.min(1, (1 - edge) * 9)
  }
  context.putImageData(image, 0, 0)
  printCache.set(key, context.canvas)
  return context.canvas
}

/** Empreinte telle que la poudre la montre : « level » zones lisibles sur 8. */
function dustedPrint(seed, level) {
  const context = layer(PRINT_W, PRINT_H)
  if (level > 0) context.drawImage(ridges(seed, '#e8e8e2'), 0, 0)
  const next = random(seed + 11)
  context.globalCompositeOperation = 'destination-out'
  for (let i = 0; i < (8 - level) * 5; i++) {
    const x = next() * PRINT_W, y = next() * PRINT_H, r = 34 + next() * 46
    const hole = context.createRadialGradient(x, y, 4, x, y, r)
    hole.addColorStop(0, '#000e')
    hole.addColorStop(1, '#0000')
    context.fillStyle = hole
    context.fillRect(x - r, y - r, r * 2, r * 2)
  }
  return context.canvas
}
