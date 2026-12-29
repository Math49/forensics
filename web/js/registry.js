'use strict'
// Terminal du fichier d'empreintes.

{
  let root, note, results, typing, busy = false

  const tell = (text, bad) => {
    note.textContent = text
    note.classList.toggle('bad', !!bad)
  }

  const show = (people, removable) => {
    results.innerHTML = people.length
      ? `<ul class="cards">${people.map((p, i) => personCard(p, i, { extra: removable ? `<button class="sec" data-remove="${Number(p.id)}">${t('remove')}</button>` : '' })).join('')}</ul>`
      : `<p class="empty">${t('find_none')}</p>`
  }

  async function add(button) {
    if (busy) return
    busy = button.disabled = true
    tell(t('add_wait'))
    const { result, error } = await call('add')
    busy = false
    if (!root?.isConnected) return
    button.disabled = false
    if (!result) return tell(error || '', true)
    tell(t('add_done', result.name))
    show([result], false)
  }

  async function find(text) {
    if (text.trim().length < 2) return results.replaceChildren()
    const { result, error } = await call('search', text.trim())
    if (!root?.isConnected) return
    if (!result) return tell(error || '', true)
    show(result, true)
  }

  async function remove(button) {
    if (!button.dataset.sure) {
      button.dataset.sure = 1
      button.textContent = t('remove_sure')
      return
    }
    button.disabled = true
    const { result, error } = await call('remove', Number(button.dataset.remove))
    if (!root?.isConnected) return
    if (result) button.closest('li').remove()
    else {
      tell(error || '', true)
      button.disabled = false
    }
  }

  screens.registry = {
    open(section) {
      root = section
      busy = false
      root.className = 'monitor'
      root.innerHTML = `<div class="lab" style="display:block"><div class="scroll" style="height:100%">${gradient}
        <div class="headrow"><h2 style="font-size:26px">${t('registry')}</h2><button class="sec" data-quit>${t('close')}</button></div>
        <div class="card"><h3 class="lead">${t('add_title')}</h3><p class="mut">${t('add_text')}</p><div class="act"><button class="pri" data-add>${t('add')}</button></div><p class="note" role="status"></p></div>
        <div class="card"><h3>${t('find')}</h3><div class="find"><input type="text" maxlength="60" aria-label="${t('find')}" spellcheck="false" autocomplete="off"></div><div data-results></div></div></div></div>`
      note = $('.note', root)
      results = $('[data-results]', root)
      $('input', root).oninput = event => {
        clearTimeout(typing)
        typing = setTimeout(find, 300, event.target.value)
      }
      root.onclick = event => {
        const button = event.target.closest('button')
        if (!button) return
        if (button.dataset.quit !== undefined) quit()
        else if (button.dataset.add !== undefined) add(button)
        else if (button.dataset.remove) remove(button)
      }
    },
    photo() {
      tell(t('add_photo'))
    },
    leave() {
      clearTimeout(typing)
      root = null
    }
  }
}
