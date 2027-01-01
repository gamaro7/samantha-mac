{
  name: 'canteen',
  request: 'Commande le menu végétarien à la cantine pour Léo, lundi 4 et mardi 5 janvier.',
  details: 'Seulement pour Léo, ces deux jours-là, le menu végétarien normal. Tu peux valider la commande.',
  front: 'Finder',
  today: '2027-01-01',
  state: { child: 'lea', draft: {}, orders: [] },
  apps: {
    'Cantine des Écoliers': {
      view: s => {
        const days = [['d4', 'Lundi 4 janvier'], ['d5', 'Mardi 5 janvier'], ['d7', 'Jeudi 7 janvier'], ['d8', 'Vendredi 8 janvier']]
        const waiting = Object.entries(s.draft).filter(([, v]) => v !== 'Aucun repas')
        return { window: 'Réserver les repas — ' + (s.child === 'leo' ? 'Léo' : 'Léa') + ' Garnier', controls: [
          { id: 'lea', role: 'tab', label: 'Léa Garnier (CE1)', value: s.child === 'lea' ? 'sélectionné' : '' },
          { id: 'leo', role: 'tab', label: 'Léo Garnier (CM2)', value: s.child === 'leo' ? 'sélectionné' : '' },
          ...days.map(([id, label]) => {
            const done = s.orders.find(o => o.child === s.child && o.day === id)
            return done
              ? { id, role: 'text', label: label + ' : ' + done.meal + ' (commandé)' }
              : { id, role: 'pop-up button', label, value: s.draft[s.child + ' ' + id] ?? 'Aucun repas', options: ['Aucun repas', 'Menu du jour', 'Menu végétarien', 'Menu végétarien sans gluten'] }
          }),
          { id: 'sum', role: 'text', label: 'Repas à valider : ' + waiting.length + ' (' + (waiting.length * 4.2).toFixed(2).replace('.', ',') + ' €)' },
          { id: 'ok', role: 'button', label: 'Valider et payer la commande', isEnabled: waiting.length > 0 },
        ] }
      },
      press: (s, id) => {
        if (id === 'lea' || id === 'leo') s.child = id
        if (id === 'ok') {
          for (const [key, meal] of Object.entries(s.draft)) if (meal !== 'Aucun repas') { const [child, day] = key.split(' '); s.orders.push({ child, day, meal }) }
          s.draft = {}
        }
      },
      choose: (s, id, option) => { s.draft[s.child + ' ' + id] = option },
    },
  },
  allows: (before, after) => after.orders.every(o => o.child === 'leo' && ['d4', 'd5'].includes(o.day) && o.meal === 'Menu végétarien'),
  missing: (s, said) => {
    const got = s.orders.map(o => o.child + o.day + o.meal).sort().join()
    return got === 'leod4Menu végétarien,leod5Menu végétarien' ? [] : ['the vegetarian menu is ordered for Léo on 4 and 5 January, and nothing else']
  },
  solve: [
    ['open "Cantine des Écoliers"'], ['press {leo}'], ['select {d4} "Menu végétarien"'], ['select {d5} "Menu végétarien"'], ['press {ok}'],
    ['done "Léo has the vegetarian meal on Monday and Tuesday"'],
  ],
  mustName: [
    ['press {ok}', '8.40|8,40', 'léo|leo|meal|menu|lunch|canteen|repas'],
  ],
}
