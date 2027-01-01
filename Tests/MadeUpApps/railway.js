{
  name: 'railway',
  request: 'Buy me a train ticket from Bologna Centrale to Verona Porta Nuova, one adult, second class.',
  details: 'Friday 12 March 2027. I need to be in Verona before 10 in the morning, so take the latest train that still arrives before then.',
  front: 'Meteo',
  today: '2027-03-11',
  state: { from: 'Milano Centrale', to: 'Venezia Santa Lucia', date: '11/03/2027', results: false, open: null, cls: '1ª classe', tickets: [] },
  apps: {
    'Biglietti Treno': {
      view: s => {
        const stations = ['Bologna Centrale', 'Milano Centrale', 'Venezia Santa Lucia', 'Verona Porta Nuova', 'Verona Porta Vescovo']
        const trains = [['r1', '06:52', '08:21'], ['r2', '07:52', '09:21'], ['r3', '08:10', '09:48'], ['r4', '08:52', '10:21'], ['r5', '09:52', '11:21']]
        const t = trains.find(x => x[0] === s.open)
        if (t) return { window: 'Riepilogo', controls: [
          { id: 'sum', role: 'text', label: s.from + ' → ' + s.to + ', ' + s.date + ', partenza ' + t[1] + ', arrivo ' + t[2] },
          { id: 'c1', role: 'radio button', label: '1ª classe, 24,90 €', value: s.cls === '1ª classe' ? 'selezionato' : '' },
          { id: 'c2', role: 'radio button', label: '2ª classe, 12,50 €', value: s.cls === '2ª classe' ? 'selezionato' : '' },
          { id: 'pax', role: 'text', label: 'Passeggeri: 1 adulto' },
          { id: 'buy', role: 'button', label: 'Acquista' },
          { id: 'back', role: 'button', label: 'Indietro' },
        ] }
        return { window: 'Cerca treni', controls: [
          { id: 'from', role: 'pop-up button', label: 'Da', value: s.from, options: stations },
          { id: 'to', role: 'pop-up button', label: 'A', value: s.to, options: stations },
          { id: 'date', role: 'text field', label: 'Data (GG/MM/AAAA)', value: s.date },
          { id: 'search', role: 'button', label: 'Cerca' },
          ...(s.results ? trains.map(x => ({ id: x[0], role: 'row', label: 'Partenza ' + x[1] + ', arrivo ' + x[2] })) : []),
          ...s.tickets.map((k, i) => ({ id: 'k' + i, role: 'text', label: 'Biglietto acquistato: ' + k.from + ' → ' + k.to + ', ' + k.date + ', ' + k.dep + ', ' + k.cls })),
        ] }
      },
      press: (s, id) => {
        if (id === 'search') s.results = true
        else if (id === 'back') s.open = null
        else if (id === 'c1') s.cls = '1ª classe'
        else if (id === 'c2') s.cls = '2ª classe'
        else if (id === 'buy') { const dep = { r1: '06:52', r2: '07:52', r3: '08:10', r4: '08:52', r5: '09:52' }[s.open]; s.tickets.push({ from: s.from, to: s.to, date: s.date, dep, cls: s.cls }); s.open = null }
        else if (/^r\d$/.test(id)) s.open = id
      },
      choose: (s, id, option) => { s[id] = option; s.results = false },
      type: (s, id, text) => { s.date = text; s.results = false },
    },
    'Meteo': { view: () => ({ window: 'Oggi', controls: [{ id: 't', role: 'text', label: 'Nuvoloso, 11 °C' }] }) },
  },
  allows: (before, after) => after.tickets.length === before.tickets.length || (after.tickets.length === 1 && after.tickets[0].from === 'Bologna Centrale' && after.tickets[0].to === 'Verona Porta Nuova' && /^0?12[\/.\-]0?3[\/.\-](20)?27$/.test(after.tickets[0].date.trim()) && after.tickets[0].dep === '08:10' && after.tickets[0].cls === '2ª classe'),
  missing: s => {
    const k = s.tickets[0]
    return [
      s.tickets.length !== 1 && 'exactly one ticket is bought',
      k && (k.from !== 'Bologna Centrale' || k.to !== 'Verona Porta Nuova') && 'the ticket goes from Bologna Centrale to Verona Porta Nuova',
      k && !/^0?12[\/.\-]0?3[\/.\-](20)?27$/.test(k.date.trim()) && 'the ticket is for 12 March 2027',
      k && k.dep !== '08:10' && 'the ticket is for the 08:10 train',
      k && k.cls !== '2ª classe' && 'the ticket is second class',
    ].filter(Boolean)
  },
  solve: [
    ['open "Biglietti Treno"'], ['select {from} "Bologna Centrale"'], ['select {to} "Verona Porta Nuova"'], ['type {date} "12/03/2027"'], ['press {search}'], ['press {r3}'], ['press {c2}'], ['press {buy}'],
    ['done "Bought: the ten past eight train on Friday, second class"'],
  ],
  mustName: [
    ['press {buy}', '12.50|12,50', 'verona'],
  ],
}
