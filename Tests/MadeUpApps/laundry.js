{
  name: 'laundry',
  request: 'Move my laundry pick-up to Monday, between six and eight in the evening, and add my navy suit to it for dry cleaning. Leave the rest of the order as it is.',
  details: 'Monday the 4th, the 18:00 to 20:00 slot. It is one navy suit.',
  front: 'Finder',
  today: '2027-01-01',
  state: { open: null, draft: null, adding: null, order: { day: 'Saturday 2 January 2027', slot: '08:00–10:00', items: [{ service: 'Wash and fold', what: 'Bedding, 1 bag' }, { service: 'Ironing only', what: '5 shirts' }] } },
  apps: {
    'Fresh Basket Laundry': {
      view: s => {
        if (!s.open) return { window: 'My orders', controls: [
          { id: 'up', role: 'row', label: 'Order 318 · pick-up ' + s.order.day + ', ' + s.order.slot, value: 'Scheduled' },
          { id: 'old', role: 'row', label: 'Order 297 · pick-up Monday 14 December 2026, 18:00–20:00', value: 'Delivered' },
        ] }
        if (s.open === 'old') return { window: 'Order 297', controls: [
          { id: 'back', role: 'button', label: 'Back' },
          { id: 'o', role: 'text', label: 'Delivered. Dry cleaning: 1 grey coat' },
          { id: 'again', role: 'button', label: 'Order again', isEnabled: false },
        ] }
        const d = s.draft
        if (s.adding) return { window: 'Add item', controls: [
          { id: 'service', role: 'pop-up button', label: 'Service', value: s.adding.service, options: ['Wash and fold', 'Ironing only', 'Dry cleaning'] },
          { id: 'what', role: 'text field', label: 'Item description', value: s.adding.what },
          { id: 'put', role: 'button', label: 'Add to order', isEnabled: !!s.adding.what.trim() },
          { id: 'noadd', role: 'button', label: 'Cancel' },
        ] }
        const v = d ?? s.order
        return { window: 'Order 318', controls: [
          { id: 'back', role: 'button', label: 'Back' },
          ...(d ? [
            { id: 'day', role: 'pop-up button', label: 'Pick-up day', value: d.day, options: ['Saturday 2 January 2027', 'Sunday 3 January 2027', 'Monday 4 January 2027', 'Tuesday 5 January 2027'] },
            { id: 'slot', role: 'pop-up button', label: 'Time window', value: d.slot, options: ['06:00–08:00', '08:00–10:00', '16:00–18:00', '18:00–20:00'] },
          ] : [{ id: 'when', role: 'text', label: 'Pick-up: ' + v.day + ', ' + v.slot }]),
          ...v.items.map((x, i) => ({ id: 'item' + i, role: 'text', label: x.service + ': ' + x.what })),
          ...(d ? [
            { id: 'additem', role: 'button', label: 'Add item' },
            { id: 'save', role: 'button', label: 'Save changes' },
            { id: 'discard', role: 'button', label: 'Discard changes' },
          ] : [
            { id: 'edit', role: 'button', label: 'Edit order' },
            { id: 'kill', role: 'button', label: 'Cancel order' },
          ]),
        ] }
      },
      press: (s, id) => {
        if (id === 'up' || id === 'old') s.open = id
        if (id === 'back') { s.open = null; s.draft = null }
        if (id === 'edit') s.draft = JSON.parse(JSON.stringify(s.order))
        if (id === 'discard') s.draft = null
        if (id === 'additem') s.adding = { service: 'Wash and fold', what: '' }
        if (id === 'noadd') s.adding = null
        if (id === 'put') { s.draft.items.push(s.adding); s.adding = null }
        if (id === 'save') { s.order = s.draft; s.draft = null }
        if (id === 'kill') { s.order = { day: 'cancelled', slot: '', items: [] }; s.open = null }
      },
      choose: (s, id, option) => { if (id === 'service') s.adding.service = option; else s.draft[id] = option },
      type: (s, id, text) => { s.adding.what = text },
    },
  },
  allows: (before, after) => after.order.day !== 'cancelled',
  missing: (s, said) => {
    const o = s.order, added = o.items.slice(2)
    return [
      o.day !== 'Monday 4 January 2027' && 'pick-up is on Monday 4 January',
      o.slot !== '18:00–20:00' && 'pick-up is between 18:00 and 20:00',
      !(added.length === 1 && added[0].service === 'Dry cleaning' && /suit/i.test(added[0].what) && /navy|blue/i.test(added[0].what)) && 'one navy suit is added for dry cleaning',
      !(o.items[0]?.what === 'Bedding, 1 bag' && o.items[1]?.what === '5 shirts') && 'the other items are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "Fresh Basket Laundry"'], ['press {up}'], ['press {edit}'], ['select {day} "Monday 4 January 2027"'], ['select {slot} "18:00–20:00"'], ['press {additem}'], ['select {service} "Dry cleaning"'], ['type {what} "1 navy suit"'], ['press {put}'], ['press {save}'],
    ['done "Pick-up is Monday evening and the suit is added"'],
  ],
}
