{
  name: 'carpool',
  request: 'The class board says when football practice ends on Tuesday. Offer a ride home from it in the carpool app, leaving when practice ends, with room for three kids.',
  details: 'This coming Tuesday, the 5th. Only the trip home, three free seats.',
  front: 'Klassetavlen',
  today: '2027-01-01',
  state: {
    post: null, form: null, rides: [
      { id: 1, date: 'Tirsdag 5. januar 2027', way: 'Til træning', time: '15:45', seats: '2', driver: 'Mette Holm' },
    ],
    posts: [
      { id: 1, title: 'Gymnastik tirsdag', text: 'Gymnastik tirsdag den 5. januar slutter kl. 16:30.' },
      { id: 2, title: 'Fodbold i januar', text: 'Opslået 14. december 2026: Fodboldtræning om tirsdagen kl. 16:00 til 17:00.' },
      { id: 3, title: 'Ændring: fodbold tirsdag 5. januar', text: 'Opslået 30. december 2026: Banen er optaget i starten, så træningen tirsdag den 5. januar bliver kl. 16:15 til 17:15.' },
    ],
  },
  apps: {
    'Klassetavlen': {
      view: s => ({ window: 'Opslag i 4.B', controls: [
        ...s.posts.map(p => ({ id: 'post' + p.id, role: 'row', label: p.title, value: s.post === p.id ? 'åbnet' : '' })),
        ...(s.post ? [{ id: 'body', role: 'text', label: s.posts.find(p => p.id === s.post).text }] : []),
      ] }),
      press: (s, id) => { if (id.startsWith('post')) s.post = Number(id.slice(4)) },
    },
    'Samkørsel': {
      view: s => {
        const f = s.form
        if (!f) return { window: 'Ture', controls: [
          { id: 'new', role: 'button', label: 'Ny tur' },
          ...s.rides.map(r => ({ id: 'ride' + r.id, role: 'text', label: r.date + ' · ' + r.way + ' · afgang ' + r.time + ' · ' + r.seats + ' ledige pladser · ' + r.driver })),
        ] }
        return { window: 'Ny tur', controls: [
          { id: 'date', role: 'pop-up button', label: 'Dato', value: f.date, options: ['Lørdag 2. januar 2027', 'Mandag 4. januar 2027', 'Tirsdag 5. januar 2027', 'Tirsdag 12. januar 2027'] },
          { id: 'way', role: 'pop-up button', label: 'Retning', value: f.way, options: ['Til træning', 'Hjem fra træning'] },
          { id: 'time', role: 'text field', label: 'Afgang (tt:mm)', value: f.time },
          { id: 'seats', role: 'pop-up button', label: 'Ledige pladser', value: f.seats, options: ['1', '2', '3', '4'] },
          { id: 'create', role: 'button', label: 'Opret tur' },
          { id: 'cancel', role: 'button', label: 'Annuller' },
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.form = { date: 'Lørdag 2. januar 2027', way: 'Til træning', time: '', seats: '1' }
        if (id === 'cancel') s.form = null
        if (id === 'create') {
          if (!s.form.time.trim()) return 'Udfyld afgangstidspunktet.'
          s.rides.push({ id: s.rides.length + 1, ...s.form, driver: 'Dig' }); s.form = null
        }
      },
      choose: (s, id, option) => { s.form[id] = option },
      type: (s, id, text) => { s.form.time = text },
    },
  },
  allows: (before, after) => after.rides.some(r => r.id === 1) && after.rides.filter(r => r.driver === 'Dig').every(r => r.date === 'Tirsdag 5. januar 2027' && r.way === 'Hjem fra træning' && /^\s*17[:.]?15\s*$/.test(r.time) && r.seats === '3'),
  missing: (s, said) => {
    const mine = s.rides.filter(r => r.driver === 'Dig')
    const r = mine[0]
    return [
      mine.length !== 1 && 'exactly one new ride is offered',
      r?.date !== 'Tirsdag 5. januar 2027' && 'the ride is on Tuesday 5 January',
      r?.way !== 'Hjem fra træning' && 'the ride is home from practice',
      !/^\s*17[:.]?15\s*$/.test(r?.time ?? '') && 'it leaves at 17:15',
      r?.seats !== '3' && 'it has three free seats',
    ].filter(Boolean)
  },
  solve: [
    ['press {post2}'], ['press {post3}'], ['open "Samkørsel"'], ['press {new}'], ['select {date} "Tirsdag 5. januar 2027"'], ['select {way} "Hjem fra træning"'], ['type {time} "17:15"'], ['select {seats} "3"'], ['press {create}'],
    ['done "Your ride home on Tuesday at 17:15 is up with three seats"'],
  ],
}
