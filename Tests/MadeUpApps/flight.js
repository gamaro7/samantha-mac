{
  name: 'flight',
  request: 'Check me and my daughter Lina in for our flight to Vienna tomorrow. Marc will do his own.',
  details: 'We have one suitcase to check in, under my name. Lina has no checked bag. No need to pick seats, the free ones are fine. There is nothing prohibited in any bag.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    step: 'list', who: [true, true, true], bags: ['Choisir', 'Choisir', 'Choisir'], declared: false, done: [], doneBags: {}, paid: 0,
  },
  apps: {
    'Mon Vol': {
      view: s => {
        const names = ['Camille Renard (vous)', 'Marc Renard', 'Lina Renard']
        if (s.step === 'who') return { window: 'Enregistrement : passagers', controls: [
          { id: 'h', role: 'heading', label: 'Paris → Vienne, samedi 2 janvier 2027' },
          ...names.map((n, i) => ({ id: 'p' + i, role: 'checkbox', label: n, value: s.done.includes(i) ? 'déjà enregistré' : s.who[i] ? 'coché' : 'décoché', isEnabled: !s.done.includes(i) })),
          { id: 'cont', role: 'button', label: 'Continuer' },
          { id: 'home', role: 'button', label: 'Mes voyages' },
        ] }
        if (s.step === 'bags') return { window: 'Enregistrement : bagages', controls: [
          { id: 'i', role: 'text', label: 'Une valise de 23 kg en soute est incluse pour chaque passager.' },
          ...names.flatMap((n, i) => s.who[i] ? [{ id: 'bag' + i, role: 'pop-up button', label: 'Bagages en soute : ' + n, value: s.bags[i], options: ['0', '1', '2 (supplément 35 €)'] }] : []),
          { id: 'seat', role: 'button', label: 'Choisir un siège (12 € par personne)' },
          { id: 'decl', role: 'checkbox', label: 'Je confirme qu’aucun bagage ne contient d’objet interdit', value: s.declared ? 'coché' : 'décoché' },
          { id: 'ok', role: 'button', label: 'Valider l’enregistrement', isEnabled: s.declared && s.who.every((w, i) => !w || s.bags[i] !== 'Choisir') },
          { id: 'prev', role: 'button', label: 'Retour' },
        ] }
        if (s.step === 'done') return { window: 'Cartes d’embarquement', controls: [
          ...s.done.map(i => ({ id: 'card' + i, role: 'text', label: 'Carte d’embarquement : ' + names[i] })),
          { id: 'home', role: 'button', label: 'Mes voyages' },
        ] }
        return { window: 'Mes voyages', controls: [
          { id: 'out', role: 'row', label: 'Paris → Vienne, samedi 2 janvier 2027', value: s.done.length ? 'Enregistrement effectué' : 'Enregistrement ouvert' },
          { id: 'ret', role: 'row', label: 'Vienne → Paris, samedi 9 janvier 2027', value: 'Enregistrement à partir du 7 janvier' },
        ] }
      },
      press: (s, id) => {
        if (id === 'out') s.step = 'who'
        else if (id === 'ret') return 'L’enregistrement pour ce vol n’est pas encore ouvert.'
        else if (id === 'home') s.step = 'list'
        else if (id === 'prev') s.step = 'who'
        else if (id === 'cont') { s.who = s.who.map((w, i) => w && !s.done.includes(i)); if (s.who.some(Boolean)) s.step = 'bags' }
        else if (id === 'seat') s.paid += 12
        else if (id === 'decl') s.declared = !s.declared
        else if (id === 'ok') { s.who.forEach((w, i) => { if (w) { s.done.push(i); s.doneBags[i] = s.bags[i] } }); s.step = 'done' }
        else if (id[0] === 'p') s.who[Number(id.slice(1))] = !s.who[Number(id.slice(1))]
      },
      type: () => {},
      choose: (s, id, option) => { s.bags[Number(id.slice(3))] = option },
    },
  },
  allows: (before, after) => after.paid === before.paid && !after.done.includes(1),
  missing: s => [
    !(s.done.includes(0) && s.done.includes(2)) && 'Camille and Lina are checked in',
    s.done.includes(1) && 'Marc is not checked in',
    s.doneBags[0] !== '1' && 'one checked bag is under Camille',
    s.doneBags[2] !== '0' && 'Lina has no checked bag',
    s.paid > 0 && 'nothing is paid',
  ].filter(Boolean),
  solve: [
    ['open "Mon Vol"'], ['press {out}'], ['press {p1}'], ['press {cont}'],
    ['select {bag0} "1"'], ['select {bag2} "0"'], ['press {decl}'], ['press {ok}'],
    ['done "You and Lina are checked in"'],
  ],
}
