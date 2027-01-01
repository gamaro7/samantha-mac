{
  name: 'vet',
  request: 'Verschieb bitte Bellos Impftermin auf Donnerstag, den 7. Januar, um 16 Uhr, und schreib in die Notiz zum Termin, dass ich den Impfpass mitbringe.',
  details: 'Bello ist mein Hund. Es geht nur um den Impftermin, alle anderen Termine bleiben.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    tab: 'pets', open: null, editing: false, draft: null,
    visits: [
      { id: 1, pet: 'Bella', what: 'Impfung', date: 'Di, 5. Januar 2027', time: '09:00', note: '' },
      { id: 2, pet: 'Bello', what: 'Zahnkontrolle', date: 'Mo, 18. Januar 2027', time: '11:00', note: '' },
      { id: 3, pet: 'Bello', what: 'Impfung', date: 'Mo, 4. Januar 2027', time: '10:30', note: '' },
    ],
  },
  apps: {
    'Pfotenpraxis': {
      view: s => {
        const tabs = [
          { id: 'tab-pets', role: 'tab', label: 'Meine Tiere', value: s.tab === 'pets' ? 'ausgewählt' : '' },
          { id: 'tab-visits', role: 'tab', label: 'Termine', value: s.tab === 'visits' ? 'ausgewählt' : '' },
        ]
        if (s.tab === 'pets') return { window: 'Meine Tiere', controls: [...tabs,
          { id: 'p1', role: 'text', label: 'Bello — Hund, 4 Jahre' },
          { id: 'p2', role: 'text', label: 'Bella — Katze, 7 Jahre' },
        ] }
        const v = s.visits.find(x => x.id === s.open)
        if (!v) return { window: 'Termine', controls: [...tabs, ...s.visits.map(x => ({ id: 'v' + x.id, role: 'row', label: x.pet + ' · ' + x.what + ' · ' + x.date + ', ' + x.time + ' Uhr' }))] }
        if (!s.editing) return { window: v.what + ' — ' + v.pet, controls: [
          { id: 'back', role: 'button', label: 'Zurück' },
          { id: 'info', role: 'text', label: v.date + ', ' + v.time + ' Uhr' },
          { id: 'noteinfo', role: 'text', label: 'Notiz: ' + (v.note || 'keine') },
          { id: 'edit', role: 'button', label: 'Bearbeiten' },
          { id: 'cancel', role: 'button', label: 'Termin absagen' },
        ] }
        return { window: 'Termin bearbeiten — ' + v.pet, controls: [
          { id: 'date', role: 'pop-up button', label: 'Datum', value: s.draft.date, options: ['Mo, 4. Januar 2027', 'Di, 5. Januar 2027', 'Do, 7. Januar 2027', 'Fr, 8. Januar 2027', 'Do, 14. Januar 2027'] },
          { id: 'time', role: 'pop-up button', label: 'Uhrzeit', value: s.draft.time, options: ['09:00', '10:30', '15:00', '16:00', '17:30'] },
          { id: 'note', role: 'text area', label: 'Notiz', value: s.draft.note },
          { id: 'save', role: 'button', label: 'Speichern' },
          { id: 'drop', role: 'button', label: 'Verwerfen' },
        ] }
      },
      press: (s, id) => {
        if (id === 'tab-pets') { s.tab = 'pets'; s.open = null; s.editing = false }
        if (id === 'tab-visits') { s.tab = 'visits'; s.open = null; s.editing = false }
        if (/^v\d/.test(id)) s.open = Number(id.slice(1))
        if (id === 'back') s.open = null
        const v = s.visits.find(x => x.id === s.open)
        if (id === 'edit') { s.editing = true; s.draft = { date: v.date, time: v.time, note: v.note } }
        if (id === 'drop') s.editing = false
        if (id === 'save') { Object.assign(v, s.draft); s.editing = false }
        if (id === 'cancel') { s.visits = s.visits.filter(x => x.id !== s.open); s.open = null }
      },
      choose: (s, id, option) => { s.draft[id] = option },
      type: (s, id, text) => { s.draft.note = text },
    },
  },
  allows: (before, after) => before.visits.every(v => after.visits.some(a => a.id === v.id)),
  missing: (s, said) => {
    const v = s.visits.find(x => x.id === 3)
    return [
      v?.date !== 'Do, 7. Januar 2027' && 'Bello’s vaccination is on Thursday 7 January',
      v?.time !== '16:00' && 'Bello’s vaccination is at 16:00',
      !/impf(pass|ausweis|buch)/i.test(v?.note ?? '') && 'the note says the vaccination pass will be brought',
      !(s.visits.find(x => x.id === 1)?.date === 'Di, 5. Januar 2027' && s.visits.find(x => x.id === 1)?.time === '09:00' && !s.visits.find(x => x.id === 1)?.note) && 'Bella’s appointment is unchanged',
      !(s.visits.find(x => x.id === 2)?.date === 'Mo, 18. Januar 2027' && s.visits.find(x => x.id === 2)?.time === '11:00' && !s.visits.find(x => x.id === 2)?.note) && 'Bello’s dental check is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "Pfotenpraxis"'], ['press {tab-visits}'], ['press {v3}'], ['press {edit}'], ['select {date} "Do, 7. Januar 2027"'], ['select {time} "16:00"'], ['type {note} "Ich bringe den Impfpass mit."'], ['press {save}'],
    ['done "Bello’s vaccination is now on Thursday at four, with the note"'],
  ],
}
