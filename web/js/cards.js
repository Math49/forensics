'use strict'
// Fiche d'une personne, et rapport d'analyse.

const SHAPE = '<svg class="shape" viewBox="0 -8 240 184" preserveAspectRatio="xMidYMax meet" aria-hidden="true"><circle cx="120" cy="74" r="36" fill="currentColor"/><path fill="currentColor" d="M44 176c4-46 40-56 76-56s72 10 76 56z"/></svg>'

/** Seule une image produite par le jeu est acceptée. */
const photo = person => /^data:image\/jpeg;base64,[A-Za-z0-9+/=]+$/.test(person.photo || '')
  ? `<img src="${person.photo}" alt="${esc(t('photo_of', person.name))}">` : SHAPE

function matchRow(markers, match) {
  return `<ol aria-hidden="true">${[...markers].map((c, i) => c === '_' ? '<li class="u">–</li>' : `<li${match[i] === '1' ? '' : ' class="n"'}>${c}</li>`).join('')}</ol>`
}

/** @param options { best, out, markers, extra } */
function personCard(person, index, options = {}) {
  const rows = [['birth', person.birthdate], ['height', person.height && `${person.height} cm`], ['phone', person.phone]].filter(row => row[1])
  const score = person.percent !== undefined ? ring(person.percent, person.percent + ' %') : ''
  return `<li style="--i:${index}" class="${options.out ? 'out' : options.best ? 'best' : ''}"><div class="pic">${photo(person)}${score}</div><div class="body"><h4>${esc(person.name)}</h4><dl>${rows.map(([key, value]) => `<dt>${t(key)}</dt><dd>${esc(value)}</dd>`).join('')}</dl>${options.markers ? matchRow(options.markers, person.match) : ''}</div>${options.extra || ''}</li>`
}

const plural = (key, count) => t(`${key}_${count > 1 ? 'n' : count}`, count)

/** Douilles : l'arme, son numéro et la quantité. Rien sur le tireur. */
const casingView = result => `<h3 class="lead">${t('ballistics')}</h3><p>${t(result.serial ? 'ballistics_text' : 'ballistics_filed')}</p></div>
    <dl class="facts all big">${[['weapon', result.weapon], ['serial', result.serial || t('illegible')], ['quantity', plural('casings', result.count)]].map(([key, value]) => `<div class="card"><dt>${t(key)}</dt><dd>${esc(value)}</dd></div>`).join('')}</dl>`

function reportView(report) {
  const { result } = report
  const blood = report.kind === 'blood'
  const people = result.suspects
  const title = blood ? t(report.code ? 'code_title' : 'unreadable_blood') : result.reason === 'unreadable' ? t('unreadable') : result.reason === 'too_many_matches' ? t('too_many') : plural('suspects', people.length)
  const facts = [
    ['seal', report.seal], ['origin', report.origin], ['collected', `${report.collectedAt}, ${report.collector}`],
    ['analysed', `${report.at}, ${report.officer}`], ['case_short', report.caseRef], ['contaminated', report.contaminatedBy, 'bad']
  ].filter(fact => fact[1])

  return `<div class="card all"><p class="mut">${esc(t('report', report.number))}</p>${report.kind === 'casing' ? casingView(result) : `<h3 class="lead">${title}</h3>
    ${blood ? (report.code ? `<div class="code">${esc(niceCode(report.code))}</div><p>${t('code_text')}</p>` : '') : `<ol class="reads">${[...result.markers].map(c => `<li${c === '_' ? ' class="u"' : ''}>${c === '_' ? '–' : c}</li>`).join('')}</ol>`}
    <p>${t(blood ? 'read_blood' : 'read', result.read)}${result.lost ? `, ${t('lost', result.lost)}` : ''}. ${result.rarity ? t('rarity', result.rarity.toLocaleString('fr-FR')) : ''} ${t('proof')}</p></div>`}
    ${blood ? `<div class="card all"><h3>${t('samd_profile')}</h3>${dnaPlot(result.markers, '#3f86ff', '#7fd0ff')}</div>` : ''}
    ${people.length ? `<ul class="cards all">${people.map((p, i) => personCard(p, i, { best: p.percent === people[0].percent, markers: result.markers })).join('')}</ul>` : ''}
    <dl class="card facts all">${facts.map(([key, value, cls]) => `<div><dt>${t(key)}</dt><dd class="${cls || ''}">${esc(value)}</dd></div>`).join('')}</dl>
    <div class="card all"><h3>${t('history')}</h3><ul class="track">${report.history.map(h => `<li><span>${esc(h.at)}</span>${esc(h.action)}<b>${esc(h.name)}</b></li>`).join('')}</ul></div>`
}

/* Rapport papier et fiche du lecteur portable */

screens.report = {
  open(root, report) {
    root.className = 'sheet-wrap'
    root.innerHTML = `<div class="lab paper">${gradient}<div class="end">${reportView(report)}</div><div class="act"><button class="sec">${t('close')}</button></div></div>`
    $('.act button', root).onclick = quit
  }
}

screens.card = {
  open(root, person) {
    root.className = 'sheet-wrap'
    root.innerHTML = `<div class="lab one"><ul class="cards">${personCard(person, 0)}</ul><button class="sec">${t('close')}</button></div>`
    $('button', root).onclick = quit
  }
}
