'use strict'
// Fournisseur : achats des nettoyeurs, et question de la police sur un numéro de lot.

{
  let root, state, note, bad

  const product = p => `<li class="card${p.left === 0 ? ' gone' : ''}"><img src="images/${esc(p.item)}.png" alt=""><h3>${esc(p.label)}</h3>
    <p class="mut">${p.uses ? t('shop_uses', p.uses) : t('shop_free')}</p>
    ${p.weekly ? `<div class="stock"><div class="barr"><u style="--w:${p.left / p.weekly * 100}%"></u></div><span>${t('shop_left', p.left)}</span></div>` : ''}
    <div class="act"><b class="num price">${money(p.price)}</b><button class="pri" data-buy="${esc(p.item)}"${p.left === 0 ? ' disabled' : ''}>${t(p.left === 0 ? 'shop_empty' : 'shop_buy')}</button></div></li>`

  function shop() {
    $('#ct', root).innerHTML = `<ul class="shop">${state.products.map(product).join('')}</ul><p class="note${bad ? ' bad' : ''}" role="status">${esc(note)}</p>`
    root.querySelectorAll('[data-buy]').forEach(b => {
      b.onclick = async () => {
        root.querySelectorAll('[data-buy]').forEach(x => { x.disabled = true })
        const { result, error } = await call('buy', b.dataset.buy)
        if (!root?.isConnected) return
        bad = !result
        note = result ? result.lot ? t('shop_bought', result.lot) : t('shop_bought_plain') : error || '…'
        if (result) state.products = result.products
        shop()
      }
    })
  }

  function ask() {
    $('#ct', root).innerHTML = `<form class="card lot"><h3 class="lead">${t('lot_title')}</h3><p class="mut">${t('lot_text')}</p>
      <div class="find"><input type="text" maxlength="10" placeholder="L-" aria-label="${t('lot_number')}" autocomplete="off" spellcheck="false"><button class="pri">${t('lot_ask')}</button></div>
      <div role="status" class="reply"></div></form>`
    $('form', root).onsubmit = async event => {
      event.preventDefault()
      const { result, error } = await call('lot', $('input', root).value)
      if (!root?.isConnected) return
      $('.reply', root).innerHTML = result
        ? `<dl class="facts">${[['lot_number', result.lot], ['lot_product', result.product], ['lot_sold', result.at]].map(([k, v]) => `<div><dt>${t(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl><p class="mut">${t('lot_nobody')}</p>`
        : `<p class="note bad">${esc(error || '…')}</p>`
    }
    $('input', root).focus()
  }

  screens.supplier = {
    open(section, data) {
      root = section
      state = data
      note = ''
      bad = false
      root.className = 'monitor'
      root.innerHTML = `<div class="lab night"><header class="nav">${icon('flask')}<h2>${esc(data.name)}</h2><button class="sec out">${t('close')}</button></header><div id="ct"></div></div>`
      $('.out', root).onclick = quit
      data.police ? ask() : shop()
    },
    leave() { root = null }
  }
}
