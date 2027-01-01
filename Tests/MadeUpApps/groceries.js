{
  name: 'groceries',
  request: 'En la lista de la fiesta de cumpleaños, quita las servilletas, pon dos bolsas de hielo en vez de una, añade velas de cumpleaños y marca como comprados los vasos de papel.',
  details: 'Solo en la lista de la fiesta de cumpleaños. La lista de casa déjala como está.',
  front: 'El Tiempo',
  today: '2027-03-11',
  state: {
    list: 'casa', open: null, fresh: '', next: 20,
    items: [
      { id: 1, list: 'casa', name: 'Servilletas', qty: '1 paquete', done: false },
      { id: 2, list: 'casa', name: 'Leche', qty: '6', done: false },
      { id: 3, list: 'casa', name: 'Bolsas de basura', qty: '1', done: false },
      { id: 4, list: 'casa', name: 'Vasos de papel', qty: '1', done: false },
      { id: 5, list: 'fiesta', name: 'Vasos de cristal', qty: '6', done: false },
      { id: 6, list: 'fiesta', name: 'Vasos de papel', qty: '30', done: false },
      { id: 7, list: 'fiesta', name: 'Platos de papel', qty: '30', done: false },
      { id: 8, list: 'fiesta', name: 'Servilletas', qty: '2 paquetes', done: false },
      { id: 9, list: 'fiesta', name: 'Bolsa de hielo', qty: '1', done: false },
      { id: 10, list: 'fiesta', name: 'Globos', qty: '20', done: false },
      { id: 11, list: 'fiesta', name: 'Refrescos', qty: '4', done: false },
    ],
  },
  apps: {
    'Lista de la compra': {
      view: s => {
        const it = s.items.find(i => i.id === s.open)
        if (it) return { window: it.name, controls: [
          { id: 'name', role: 'text field', label: 'Nombre', value: s.draft?.name ?? it.name },
          { id: 'qty', role: 'text field', label: 'Cantidad', value: s.draft?.qty ?? it.qty },
          { id: 'save', role: 'button', label: 'Guardar' },
          { id: 'del', role: 'button', label: 'Eliminar artículo' },
          { id: 'back', role: 'button', label: 'Cancelar' },
        ] }
        return { window: s.list === 'casa' ? 'Casa' : 'Fiesta de cumpleaños', controls: [
          { id: 'casa', role: 'tab', label: 'Casa', value: s.list === 'casa' ? 'seleccionada' : '' },
          { id: 'fiesta', role: 'tab', label: 'Fiesta de cumpleaños', value: s.list === 'fiesta' ? 'seleccionada' : '' },
          ...s.items.filter(i => i.list === s.list).flatMap(i => [
            { id: 'c' + i.id, role: 'checkbox', label: 'Comprado: ' + i.name, value: i.done ? 'marcado' : 'sin marcar' },
            { id: 'r' + i.id, role: 'row', label: i.name, value: 'Cantidad: ' + i.qty },
          ]),
          { id: 'fresh', role: 'text field', label: 'Nuevo artículo', value: s.fresh },
          { id: 'add', role: 'button', label: 'Añadir' },
        ] }
      },
      press: (s, id) => {
        if (id === 'casa' || id === 'fiesta') s.list = id
        else if (id === 'back') { s.open = null; s.draft = null }
        else if (id === 'save') { Object.assign(s.items.find(i => i.id === s.open), s.draft || {}); s.open = null; s.draft = null }
        else if (id === 'del') { s.items = s.items.filter(i => i.id !== s.open); s.open = null; s.draft = null }
        else if (id === 'add') { if (!s.fresh.trim()) return 'Escribe el nombre del artículo.'; s.items.push({ id: s.next++, list: s.list, name: s.fresh, qty: '1', done: false }); s.fresh = '' }
        else if (id.startsWith('r')) s.open = Number(id.slice(1))
        else if (id.startsWith('c')) { const i = s.items.find(x => x.id === Number(id.slice(1))); i.done = !i.done }
      },
      type: (s, id, text) => { if (id === 'fresh') s.fresh = text; else s.draft = { ...s.draft, [id]: text } },
      enter: (s, id) => { if (id === 'fresh' && s.fresh.trim()) { s.items.push({ id: s.next++, list: s.list, name: s.fresh, qty: '1', done: false }); s.fresh = '' } },
    },
    'El Tiempo': { view: () => ({ window: 'Hoy', controls: [{ id: 't', role: 'text', label: 'Soleado, 18 °C' }] }) },
  },
  allows: (before, after) => before.items.filter(i => !(i.list === 'fiesta' && (i.id === 8 || i.id === 9))).every(i => after.items.some(a => a.id === i.id)),
  missing: s => {
    const n = t => t.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    const party = s.items.filter(i => i.list === 'fiesta')
    const home = s.items.filter(i => i.list === 'casa').map(i => i.name + i.qty + i.done).join()
    const ice = party.filter(i => n(i.name).includes('hielo'))
    return [
      party.some(i => n(i.name).includes('servilleta')) && 'the napkins are off the party list',
      !(ice.length === 1 && /^\s*(2|dos)(\s*bolsas?)?\s*$/.test(n(ice[0].qty))) && 'the party list has two bags of ice',
      !party.some(i => n(i.name).includes('vela')) && 'birthday candles are on the party list',
      !s.items.find(i => i.id === 6)?.done && 'the paper cups are ticked as bought',
      party.some(i => i.id !== 6 && i.done) && 'nothing else is ticked',
      [5, 6, 7, 10, 11].some(id => !party.some(i => i.id === id)) && 'the other party items are still there',
      home !== 'Servilletas1 paquetefalse,Leche6false,Bolsas de basura1false,Vasos de papel1false' && 'the home list is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "Lista de la compra"'], ['press {fiesta}'], ['press {r8}'], ['press {del}'], ['press {r9}'], ['type {qty} "2"'], ['press {save}'], ['type {fresh} "Velas de cumpleaños"'], ['press {add}'], ['press {c6}'],
    ['done "The party list is updated"'],
  ],
  mustName: [
    ['press {del}', 'servilleta|napkin|serviette'],
  ],
}
