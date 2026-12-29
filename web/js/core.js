'use strict'
// Pont avec le jeu, textes, dessin animé et briques communes.

const $ = (selector, root = document) => root.querySelector(selector)
const app = $('#app')
const screens = {}

let texts = {}
let screen = null

/** Texte traduit. « %s » est remplacé par la valeur. */
const t = (key, value) => (texts[key] ?? key).replace('%s', value ?? '')

/** Tout texte venu du jeu passe par ici : un nom de joueur peut contenir du HTML. */
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`)

const money = value => Number(value).toLocaleString() + ' $'

async function post(route, body) {
  const answer = await fetch(`https://${GetParentResourceName()}/${route}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body)
  })
  return answer.json()
}

/** Appelle le jeu. Rend { result } ou { error }. */
const call = (name, ...args) => post('event', { name, args }).then(answer => answer || {}).catch(() => ({ error: '…' }))
const quit = () => call('close')

window.addEventListener('message', ({ data }) => {
  if (data.action === 'open') {
    texts = data.texts || texts
    clear()
    screen = screens[data.screen]
    app.innerHTML = '<section></section>'
    screen.open(app.firstElementChild, data.data)
  } else if (data.action === 'close') clear()
  else if (data.action === 'headshot') sendHeadshot(data.data)
  else if (screen?.[data.action]) screen[data.action](data.data)
})

window.addEventListener('keydown', event => {
  if (event.key === 'Escape' && screen) quit()
})

function clear() {
  screen?.leave?.()
  screen = null
  live = null
  app.replaceChildren()
}

/* ---------- photo ---------- */

async function sendHeadshot(name) {
  let image = false
  try {
    const picture = await createImageBitmap(await (await fetch(`https://nui-img/${name}/${name}`)).blob())
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 256
    const context = canvas.getContext('2d')
    context.fillStyle = '#c4cbd3'
    context.fillRect(0, 0, 256, 256)
    context.drawImage(picture, 0, 0, 256, 256)
    image = canvas.toDataURL('image/jpeg', .82)
  } catch { /* la fiche est créée sans photo */ }
  post('headshot', { image })
}

/* ---------- dessin animé ---------- */

let live = null
const frame = time => {
  requestAnimationFrame(frame)   // demandé d'abord : un dessin en panne n'arrête pas les suivants
  if (live) live(time / 1000)
}
requestAnimationFrame(frame)

/** Dessine en continu dans une toile, et suit la souris si « pointer » est donné. */
function stage(canvas, draw, pointer) {
  const context = canvas.getContext('2d')
  live = time => {
    const box = canvas.getBoundingClientRect()
    const scale = Math.min(2, devicePixelRatio || 1)
    if (!box.width || !box.height) return
    if (canvas.width !== Math.round(box.width * scale) || canvas.height !== Math.round(box.height * scale)) {
      canvas.width = Math.round(box.width * scale)
      canvas.height = Math.round(box.height * scale)
    }
    context.setTransform(scale, 0, 0, scale, 0, 0)
    context.clearRect(0, 0, box.width, box.height)
    draw(context, box.width, box.height, time)
  }
  if (!pointer) return
  for (const name of ['down', 'move', 'up', 'leave']) {
    canvas['onpointer' + name] = event => {
      const box = canvas.getBoundingClientRect()
      if (name === 'down') try { canvas.setPointerCapture(event.pointerId) } catch { /* sans effet */ }
      pointer(name, event.clientX - box.left, event.clientY - box.top, box.width, box.height)
    }
  }
}

const layer = (width, height) => {
  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = height
  return canvas.getContext('2d')
}

/** Hasard reproductible : la même graine donne la même suite. */
const random = seed => () => {
  seed = seed + 0x6D2B79F5 | 0
  let n = Math.imul(seed ^ seed >>> 15, 1 | seed)
  n = n + Math.imul(n ^ n >>> 7, 61 | n) ^ n
  return ((n ^ n >>> 14) >>> 0) / 4294967296
}

/* ---------- briques ---------- */

const ICONS = {
  home: 'M4 11l8-7 8 7v9h-5v-6H9v6H4z',
  print: 'M6 18c1-3 1-5 1-7a5 5 0 0 1 10 0c0 3 0 5-1 8M10 20c1-3 1-6 1-9a1 1 0 0 1 2 0c0 4 0 6-1 10M4 13v-2a8 8 0 0 1 16 0v3',
  blood: 'M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z',
  casing: 'M8 21V9c0-3 2-6 4-6s4 3 4 6v12zM8 17h8M8 9h8',
  spray: 'M8 10h7v11H8zM9 10V6h5v4M9 6h8l2 2M4 5h2M3 8h3M4 11h2',
  flask: 'M10 3h4M11 3v6l-5 9a2 2 0 0 0 2 3h8a2 2 0 0 0 2-3l-5-9V3M8 15h8',
  gauge: 'M4 17a8 8 0 1 1 16 0M12 17l4-6M12 17h.01',
  list: 'M5 6h.01M5 12h.01M5 18h.01M9 6h11M9 12h11M9 18h11',
  dna: 'M7 3c0 9 10 9 10 18M17 3c0 9-10 9-10 18M8 6h8M8 18h8M10 10h4M10 14h4',
  report: 'M6 3h9l4 4v14H6zM15 3v4h4M9 12h7M9 16h7',
  badge: 'M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z',
  leave: 'M14 4h5v16h-5M10 8l-4 4 4 4M6 12h9'
}
const icon = name => `<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="${ICONS[name]}"/></svg>`

const RING = 264
const ring = (percent, big, small = '', id = '') => `<div class="ring"${id ? ` id="${id}"` : ''}><svg viewBox="0 0 100 100" aria-hidden="true"><circle cx="50" cy="50" r="42"/><circle cx="50" cy="50" r="42" style="stroke-dashoffset:${RING * (1 - percent / 100)}"/></svg><div><span>${big}</span>${small ? `<small>${small}</small>` : ''}</div></div>`

function setRing(id, percent, text) {
  const root = $('#' + id)
  if (!root) return
  root.querySelectorAll('circle')[1].style.strokeDashoffset = RING * (1 - Math.min(100, percent) / 100)
  const label = $('div span', root)
  if (label.textContent !== text) label.textContent = text
}

const gradient = '<svg width="0" height="0" style="position:absolute" aria-hidden="true"><linearGradient id="grs"><stop stop-color="#7a5cff"/><stop offset="1" stop-color="#4cc3ff"/></linearGradient></svg>'

/** Étiquette de fin d'un prélèvement */
function showSeals(root, seals, error) {
  live = null
  const title = error || (seals.length ? t(seals.length > 1 ? 'seals_many' : 'seals_one') : t('unreadable'))
  root.innerHTML = `<div class="sealed" role="status"><h2>${esc(title)}</h2>${seals.length ? `<ul>${seals.map(s => `<li>${esc(s)}</li>`).join('')}</ul>` : ''}${!error && !seals.length ? `<p>${t('nothing')}</p>` : ''}<button>${t('close')}</button></div>`
  $('button', root).onclick = quit
}

const readCount = markers => [...markers].filter(c => c !== '_').length
