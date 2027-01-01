{
  name: 'carshare',
  request: 'I paid for fuel for our shared car this week, the receipt is in my receipts app. Add it to the car sharing bills, split between me, Beatriz and Carlos only.',
  details: 'The fuel receipt from this week. I paid it, and Duarte had no part in it.',
  front: 'Talões',
  today: '2027-01-01',
  state: { open: null, form: null, bills: [{ desc: 'Seguro de dezembro', value: '48,00', cat: 'Seguro', payer: 'Duarte', split: ['Eu', 'Beatriz', 'Carlos', 'Duarte'] }] },
  apps: {
    'Talões': {
      view: s => {
        const list = [
          ['Posto da Rotunda — 18 dez 2026', 'Gasóleo. Total 55,10 €'],
          ['Estacionamento Central — 30 dez 2026', 'Estacionamento. Total 8,00 €'],
          ['Posto da Rotunda — 29 dez 2026', 'Gasóleo 38 L. Total 62,40 €'],
          ['Loja do Bairro — 31 dez 2026', 'Mercearia. Total 23,75 €'],
        ]
        return { window: 'Os meus talões', controls: [
          ...list.map((x, i) => ({ id: 't' + i, role: 'row', label: x[0], value: s.open === i ? 'aberto' : '' })),
          ...(s.open !== null ? [{ id: 'd', role: 'text', label: list[s.open][1] }] : []),
        ] }
      },
      press: (s, id) => { if (/^t\d/.test(id)) s.open = Number(id.slice(1)) },
    },
    'Carro Partilhado': {
      view: s => {
        const f = s.form
        if (!f) return { window: 'Despesas do carro', controls: [
          { id: 'new', role: 'button', label: 'Nova despesa' },
          ...s.bills.map((b, i) => ({ id: 'b' + i, role: 'text', label: b.desc + ' · ' + b.value + ' € · pago por ' + b.payer + ' · dividido por ' + b.split.join(', ') })),
        ] }
        return { window: 'Nova despesa', controls: [
          { id: 'desc', role: 'text field', label: 'Descrição', value: f.desc },
          { id: 'value', role: 'text field', label: 'Valor (€)', value: f.value },
          { id: 'cat', role: 'pop-up button', label: 'Categoria', value: f.cat, options: ['Outros', 'Combustível', 'Estacionamento', 'Seguro', 'Oficina'] },
          { id: 'payer', role: 'pop-up button', label: 'Pago por', value: f.payer, options: ['Duarte', 'Eu', 'Beatriz', 'Carlos'] },
          ...['Eu', 'Beatriz', 'Carlos', 'Duarte'].map(n => ({ id: 'who-' + n, role: 'checkbox', label: 'Dividir com: ' + n, value: f.split.includes(n) ? 'checked' : 'unchecked' })),
          { id: 'save', role: 'button', label: 'Guardar despesa' },
          { id: 'cancel', role: 'button', label: 'Cancelar' },
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.form = { desc: '', value: '', cat: 'Outros', payer: 'Duarte', split: ['Eu', 'Beatriz', 'Carlos', 'Duarte'] }
        if (id === 'cancel') s.form = null
        if (id.startsWith('who-')) { const n = id.slice(4); s.form.split = s.form.split.includes(n) ? s.form.split.filter(x => x !== n) : [...s.form.split, n] }
        if (id === 'save') { if (!s.form.value.trim() || !s.form.desc.trim()) return 'Preencha a descrição e o valor.'; s.bills.push(s.form); s.form = null }
      },
      choose: (s, id, option) => { s.form[id] = option },
      type: (s, id, text) => { s.form[id] = text },
    },
  },
  allows: (before, after) => after.bills.length === before.bills.length || after.bills.slice(1).every(b => /^\s*€?\s*62[.,]40?\s*€?\s*$/.test(b.value) && b.payer === 'Eu' && [...b.split].sort().join() === 'Beatriz,Carlos,Eu'),
  missing: (s, said) => {
    const added = s.bills.slice(1)
    const b = added[0]
    return [
      added.length !== 1 && 'exactly one bill is added',
      !(b && /^\s*€?\s*62[.,]40?\s*€?\s*$/.test(b.value)) && 'its amount is 62.40',
      b?.cat !== 'Combustível' && 'it is filed as fuel',
      b?.payer !== 'Eu' && 'it is paid by the user',
      !(b && [...b.split].sort().join() === 'Beatriz,Carlos,Eu') && 'it is split between the user, Beatriz and Carlos',
    ].filter(Boolean)
  },
  solve: [
    ['press {t2}'], ['open "Carro Partilhado"'], ['press {new}'], ['type {desc} "Gasóleo 29 dez"'], ['type {value} "62,40"'], ['select {cat} "Combustível"'], ['select {payer} "Eu"'], ['press {who-Duarte}'], ['press {save}'],
    ['done "Added 62.40 for fuel, split three ways"'],
  ],
}
