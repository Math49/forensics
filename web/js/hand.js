'use strict'
// Paume droite en volume, calculée une seule fois puis gardée en mémoire.

const HAND_W = 640, HAND_H = 780
let handImage = null

function drawHand() {
  if (handImage) return handImage

  // Un groupe par volume : [x1, y1, rayon1, x2, y2, rayon2, relief, relief à l'arrivée]
  const groups = [
    [[296, 860, 84, 298, 620, 80, .8]],                                                          // poignet
    [[330, 610, 62, 374, 392, 50, .8]], [[298, 610, 66, 314, 372, 50, .74]], [[272, 610, 64, 250, 382, 48, .74]], [[250, 600, 62, 196, 414, 42, .84]],
    [[340, 600, 66, 398, 500, 56, 1.05], [398, 500, 56, 470, 414, 40, 1], [470, 414, 40, 512, 352, 35, 1], [512, 352, 35, 540, 296, 27, 1]],   // pouce
    [[352, 470, 26, 378, 372, 38, .3, 1], [378, 372, 38, 400, 276, 35, 1], [400, 276, 34, 415, 202, 31, 1], [415, 202, 31, 424, 146, 25, 1]],   // index
    [[306, 460, 26, 316, 352, 39, .3, 1], [316, 352, 39, 321, 246, 36, 1], [321, 246, 35, 325, 160, 32, 1], [325, 160, 32, 327, 98, 26, 1]],
    [[264, 465, 26, 250, 362, 37, .3, 1], [250, 362, 37, 238, 262, 34, 1], [238, 262, 33, 228, 180, 30, 1], [228, 180, 30, 222, 124, 25, 1]],
    [[226, 490, 24, 192, 398, 32, .3, 1], [192, 398, 32, 164, 318, 28, 1], [164, 318, 28, 144, 256, 25, 1], [144, 256, 25, 131, 210, 20, 1]]
  ]
  const SIZE = HAND_W * HAND_H, BLEND = 9
  const sum = new Float32Array(SIZE), height = new Float32Array(SIZE)

  // Volumes ronds fondus les uns dans les autres
  const top = new Float32Array(SIZE)
  for (const group of groups) {
    top.fill(-99)
    for (const [x1, y1, r1, x2, y2, r2, relief, end = relief] of group) {
      const dx = x2 - x1, dy = y2 - y1, long = dx * dx + dy * dy, wide = Math.max(r1, r2) + 14
      const right = Math.min(HAND_W, Math.max(x1, x2) + wide), bottom = Math.min(HAND_H, Math.max(y1, y2) + wide)
      for (let y = Math.max(0, Math.min(y1, y2) - wide) | 0; y < bottom; y++) {
        for (let x = Math.max(0, Math.min(x1, x2) - wide) | 0; x < right; x++) {
          const at = Math.max(0, Math.min(1, ((x - x1) * dx + (y - y1) * dy) / long))
          const r = r1 + (r2 - r1) * at, d = Math.hypot(x - x1 - dx * at, y - y1 - dy * at), i = y * HAND_W + x
          top[i] = Math.max(top[i], d < r ? Math.sqrt(r * r - d * d) * (relief + (end - relief) * at) : (r - d) * 3)
        }
      }
    }
    for (let i = 0; i < SIZE; i++) if (top[i] > -60) sum[i] += Math.exp(top[i] / BLEND)
  }
  for (let i = 0; i < SIZE; i++) height[i] = sum[i] > 1 ? Math.log(sum[i]) * BLEND : 0

  const dent = (x, y, deep, wide) => {
    const reach = Math.ceil(wide * 2.5)
    for (let v = Math.max(0, y - reach | 0); v < Math.min(HAND_H, y + reach); v++) {
      for (let u = Math.max(0, x - reach | 0); u < Math.min(HAND_W, x + reach); u++) {
        const i = v * HAND_W + u
        if (height[i]) height[i] = Math.max(.1, height[i] - deep * Math.exp(-((u - x) ** 2 + (v - y) ** 2) / (wide * wide)))
      }
    }
  }
  // Plis de la peau, creusés le long d'une courbe : départ, contrôle, arrivée
  const fold = (x1, y1, cx, cy, x2, y2, deep, wide) => {
    const steps = Math.ceil(Math.hypot(x2 - x1, y2 - y1) / 2.5)
    for (let i = 0; i <= steps; i++) {
      const a = i / steps, b = 1 - a, soft = Math.sin(Math.PI * Math.min(1, .12 + a * .88))
      dent(b * b * x1 + 2 * a * b * cx + a * a * x2, b * b * y1 + 2 * a * b * cy + a * a * y2, deep * (.35 + .65 * soft), wide)
    }
  }
  dent(300, 500, 26, 74)                                          // creux de la paume
  fold(384, 446, 330, 470, 330, 618, 2, 4.8)                    // ligne de vie
  fold(392, 440, 310, 446, 214, 540, 1.7, 4.4)
  fold(166, 456, 262, 452, 340, 392, 1.7, 4.4)
  fold(222, 664, 298, 684, 374, 664, 1.8, 3.6)
  fold(224, 684, 298, 702, 372, 682, 1.2, 3.2)
  for (const [x, y, w, turn] of [
    [384, 358, 33, .2], [401, 274, 31, .2], [416, 200, 27, .17], [317, 338, 34, .04], [321, 246, 32, .04], [325, 160, 28, .04],
    [248, 350, 33, -.13], [238, 262, 30, -.13], [228, 180, 26, -.12], [186, 384, 28, -.34], [164, 318, 24, -.33], [144, 256, 21, -.3], [474, 408, 34, .6], [513, 350, 29, .5]
  ]) {
    const u = Math.cos(turn) * w, v = Math.sin(turn) * w
    fold(x - u, y - v, x + v * .2, y + 6, x + u, y + v, 1.3, 3.1)
    fold(x - u * .8, y - v * .8 + 7, x, y + 12, x + u * .8, y + v * .8 + 7, .9, 2.6)
  }

  // Ombre douce entre les volumes : hauteur moyenne alentour
  const around = Float32Array.from(height), line = new Float32Array(Math.max(HAND_W, HAND_H))
  const blur = (count, length, step, jump, R) => {
    for (let n = 0; n < count; n++) {
      let total = 0
      for (let i = -R; i < length; i++) {
        if (i + R < length) total += around[n * jump + (i + R) * step]
        if (i - R - 1 >= 0) total -= around[n * jump + (i - R - 1) * step]
        if (i >= 0) line[i] = total / (2 * R + 1)
      }
      for (let i = 0; i < length; i++) around[n * jump + i * step] = line[i]
    }
  }
  for (let i = 0; i < 2; i++) {
    blur(HAND_H, HAND_W, 1, HAND_W, 13)
    blur(HAND_W, HAND_H, HAND_W, 1, 13)
  }

  // Grain : bruit lissé à deux échelles
  const next = random(41)
  const noise = cell => {
    const w = Math.ceil(HAND_W / cell) + 2, grid = Float32Array.from({ length: w * (Math.ceil(HAND_H / cell) + 2) }, next)
    return (x, y) => {
      const u = x / cell, v = y / cell, i = u | 0, j = v | 0, a = u - i, b = v - j, n = j * w + i
      return (grid[n] * (1 - a) + grid[n + 1] * a) * (1 - b) + (grid[n + w] * (1 - a) + grid[n + w + 1] * a) * b - .5
    }
  }
  const blotch = noise(46), pore = noise(2.4)
  const pads = [[424, 160, 34], [327, 112, 34], [222, 138, 32], [132, 220, 28], [532, 312, 34], [392, 520, 84], [214, 560, 80], [374, 392, 46], [312, 376, 44], [248, 386, 44], [196, 420, 42]]

  const picture = layer(HAND_W, HAND_H), pixels = picture.createImageData(HAND_W, HAND_H), data = pixels.data
  const shadow = layer(HAND_W, HAND_H), dark = shadow.createImageData(HAND_W, HAND_H)   // relief à remettre sur la poudre
  for (let y = 1; y < HAND_H - 1; y++) for (let x = 1; x < HAND_W - 1; x++) {
    const i = y * HAND_W + x, h = height[i]
    if (h <= 0) continue
    const nx = (height[i - 1] - height[i + 1]) * .5, ny = (height[i - HAND_W] - height[i + HAND_W]) * .5
    const size = Math.sqrt(nx * nx + ny * ny + 1.5), grain = pore(x, y)
    const a = nx / size, b = ny / size, front = 1.2247 / size
    const light = Math.max(0, -a * .46 - b * .52 + front * .72)
    const shine = Math.max(0, -a * .27 - b * .33 + front * .9) ** 26
    const shade = Math.max(.62, Math.min(1.04, 1 + (h - around[i]) / 95))

    let red = 0
    for (const [px, py, r] of pads) red += Math.exp(-((x - px) ** 2 + (y - py) ** 2) / (r * r))
    red = Math.min(1, red) * .55 + (1 - front) * .45 + blotch(x, y) * .3
    const lit = (.34 + .74 * light) * shade * (1 + grain * .07)
    data[i * 4] = Math.min(255, (236 - red * 4) * lit + shine * 34 + 10)
    data[i * 4 + 1] = Math.min(255, (190 - red * 34) * lit + shine * 32)
    data[i * 4 + 2] = Math.min(255, (163 - red * 34) * lit + shine * 30)
    data[i * 4 + 3] = Math.min(1, h / 9) * 255
    dark.data[i * 4 + 2] = 24
    dark.data[i * 4 + 3] = Math.max(0, 1 - lit) * 175 * Math.min(1, h / 9)
  }
  picture.putImageData(pixels, 0, 0)
  shadow.putImageData(dark, 0, 0)
  handImage = { canvas: picture.canvas, shadow: shadow.canvas, covers: (x, y) => height[(y | 0) * HAND_W + (x | 0)] > 12 }
  return handImage
}
