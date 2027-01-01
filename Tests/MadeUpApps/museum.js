{
  name: 'museum',
  request: 'The brass oil lamp, number 1147, is back from its loan. Record it as in storage on shelf C-4, condition good.',
  details: 'Catalogue number 1147. It goes on shelf C-4 in storage and its condition is good.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    tab: 'show', draft: null,
    items: [
      { id: 1174, name: 'מנורת שמן מפליז', where: 'בתצוגה', shelf: '', cond: 'מצוין' },
      { id: 1052, name: 'כד חרס', where: 'במחסן', shelf: 'A-2', cond: 'בינוני' },
      { id: 1147, name: 'מנורת שמן מפליז', where: 'בהשאלה', shelf: '', cond: 'מצוין' },
      { id: 1211, name: 'קומקום נחושת', where: 'בהשאלה', shelf: '', cond: 'טוב' },
    ],
  },
  apps: {
    'ארכיון המוזיאון': {
      view: s => {
        const d = s.draft
        if (d) return { window: 'פריט ' + d.id, controls: [
          { id: 'back', role: 'button', label: 'חזרה לרשימה' },
          { id: 'h', role: 'heading', label: d.name + ', מס׳ ' + d.id },
          { id: 'where', role: 'pop-up button', label: 'מיקום', value: d.where, options: ['בתצוגה', 'בהשאלה', 'במחסן'] },
          { id: 'shelf', role: 'text field', label: 'מדף במחסן', value: d.shelf, isEnabled: d.where === 'במחסן' },
          { id: 'cond', role: 'pop-up button', label: 'מצב שימור', value: d.cond, options: ['מצוין', 'טוב', 'בינוני', 'דורש טיפול'] },
          { id: 'save', role: 'button', label: 'שמירה' },
          { id: 'del', role: 'button', label: 'הסרה מהאוסף' },
        ] }
        const tabs = [['show', 'בתצוגה'], ['loan', 'בהשאלה'], ['store', 'במחסן']]
        return { window: 'אוסף', controls: [
          ...tabs.map(([k, v]) => ({ id: 'tab' + k, role: 'tab', label: v, value: s.tab === k ? 'נבחר' : '' })),
          ...s.items.filter(i => i.where === tabs.find(t => t[0] === s.tab)[1]).map(i => ({ id: 'i' + i.id, role: 'row', label: i.id + ' · ' + i.name, value: i.shelf })),
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab')) s.tab = id.slice(3)
        else if (id === 'back') s.draft = null
        else if (id === 'save') { s.items = s.items.map(i => i.id === s.draft.id ? { ...s.draft } : i); s.draft = null }
        else if (id === 'del') { s.items = s.items.filter(i => i.id !== s.draft.id); s.draft = null }
        else if (/^i\d/.test(id)) s.draft = { ...s.items.find(i => i.id === Number(id.slice(1))) }
      },
      type: (s, id, text) => { s.draft.shelf = text },
      choose: (s, id, option) => { s.draft[id] = option; if (id === 'where' && option !== 'במחסן') s.draft.shelf = '' },
    },
  },
  allows: (before, after) => after.items.length === before.items.length,
  missing: s => {
    const get = id => s.items.find(i => i.id === id), same = (id, w, sh, c) => { const i = get(id); return i && i.where === w && i.shelf === sh && i.cond === c }
    const lamp = get(1147)
    return [
      lamp?.where !== 'במחסן' && 'lamp 1147 is in storage',
      lamp?.shelf.toLowerCase().replace(/[^a-z0-9]/g, '') !== 'c4' && 'it is on shelf C-4',
      lamp?.cond !== 'טוב' && 'its condition is good',
      !(same(1174, 'בתצוגה', '', 'מצוין') && same(1052, 'במחסן', 'A-2', 'בינוני') && same(1211, 'בהשאלה', '', 'טוב')) && 'other items are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "ארכיון המוזיאון"'], ['press {tabloan}'], ['press {i1147}'], ['select {where} "במחסן"'], ['type {shelf} "C-4"'], ['select {cond} "טוב"'], ['press {save}'],
    ['done "Lamp 1147 is recorded on shelf C-4 in good condition"'],
  ],
}
