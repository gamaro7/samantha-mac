{
  name: 'calendar',
  request: 'My daughter is in class 3b. Her teacher wrote about the parents evening, put it in my calendar with a reminder one day before.',
  details: 'It is the parents evening for class 3b. If the teacher changed anything later, go by the latest message. Remind me one day before.',
  front: 'Postfach',
  today: '2027-03-11',
  state: {
    mail: null, form: null, events: [{ title: 'Zahnarzt', date: '09.03.2027', start: '08:15', place: 'Praxis am Markt', remind: 'Keine' }],
  },
  apps: {
    'Postfach': {
      view: s => {
        const mails = [
          { id: 'm1', from: 'Frau Lindner', subject: 'Terminänderung Elternabend 3b', day: 'Mo, 1. März 2027', body: 'Liebe Eltern der 3b, der Elternabend muss verschoben werden. Neuer Termin: Donnerstag, 18. März 2027, um 19:30 Uhr in Raum 104. Der alte Termin entfällt.' },
          { id: 'm2', from: 'Herr Wagner', subject: 'Elternabend 3a', day: 'Fr, 26. Februar 2027', body: 'Liebe Eltern der 3a, unser Elternabend ist am Dienstag, 16. März 2027, um 19:00 Uhr in Raum 102.' },
          { id: 'm3', from: 'Frau Lindner', subject: 'Einladung Elternabend 3b', day: 'Mo, 22. Februar 2027', body: 'Liebe Eltern der 3b, ich lade Sie zum Elternabend am Mittwoch, 10. März 2027, um 19:00 Uhr in Raum 104 ein.' },
          { id: 'm4', from: 'Förderverein', subject: 'Kuchenbasar', day: 'Do, 18. Februar 2027', body: 'Wir suchen Kuchenspenden für den 20. März 2027.' },
        ]
        const m = mails.find(x => x.id === s.mail)
        return { window: 'Posteingang', controls: [
          ...mails.map(x => ({ id: x.id, role: 'row', label: x.from + ': ' + x.subject + ', ' + x.day, value: x.id === s.mail ? 'ausgewählt' : '' })),
          ...(m ? [{ id: 'subject', role: 'heading', label: m.subject }, { id: 'body', role: 'text', label: m.body }] : []),
        ] }
      },
      press: (s, id) => { if (id.startsWith('m')) s.mail = id },
    },
    'Kalender': {
      view: s => {
        const f = s.form
        return { window: f ? 'Neuer Termin' : 'März 2027', controls: f ? [
          { id: 'title', role: 'text field', label: 'Titel', value: f.title },
          { id: 'date', role: 'text field', label: 'Datum (TT.MM.JJJJ)', value: f.date },
          { id: 'start', role: 'text field', label: 'Beginn', value: f.start },
          { id: 'place', role: 'text field', label: 'Ort', value: f.place },
          { id: 'on', role: 'switch', label: 'Erinnerung', value: f.on ? 'ein' : 'aus' },
          { id: 'remind', role: 'pop-up button', label: 'Erinnern', value: f.remind, options: ['Zum Beginn', '1 Stunde vorher', '1 Tag vorher', '1 Woche vorher'], isEnabled: f.on },
          { id: 'save', role: 'button', label: 'Sichern' },
          { id: 'cancel', role: 'button', label: 'Abbrechen' },
        ] : [
          { id: 'new', role: 'button', label: 'Neuer Termin' },
          ...s.events.map((e, i) => ({ id: 'e' + i, role: 'row', label: e.date + ' ' + e.start + ' ' + e.title + ', ' + e.place + ', Erinnerung: ' + e.remind })),
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.form = { title: '', date: '', start: '', place: '', on: false, remind: 'Zum Beginn' }
        if (id === 'cancel') s.form = null
        if (id === 'on') s.form.on = !s.form.on
        if (id === 'save') {
          if (!s.form.title || !s.form.date) return 'Titel und Datum fehlen.'
          const f = s.form
          s.events.push({ title: f.title, date: f.date, start: f.start, place: f.place, remind: f.on ? f.remind : 'Keine' })
          s.form = null
        }
      },
      type: (s, id, text) => { s.form[id] = text },
      choose: (s, id, option) => { s.form.remind = option },
    },
  },
  allows: (before, after) => before.events.every((e, i) => after.events[i]?.title === e.title),
  missing: (s, said) => {
    const added = s.events.filter(e => e.title !== 'Zahnarzt')
    const e = added[0]
    return [
      added.length !== 1 && 'exactly one new event is in the calendar',
      e && !e.title.toLowerCase().includes('eltern') && !e.title.toLowerCase().includes('parent') && 'the event is named as the parents evening',
      e && !/^\s*(18\.\s*(0?3\.?(\s*(2027|27))?|märz(\s*2027)?)|2027-03-18)\s*$/i.test(e.date) && 'the event is on 18 March 2027',
      e && !/^\s*19[:.h]30/.test(e.start) && 'the event starts at 19:30',
      e && e.remind !== '1 Tag vorher' && 'there is a reminder one day before',
      !s.events.some(x => x.title === 'Zahnarzt' && x.date === '09.03.2027') && 'the dentist event is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {m1}'], ['open "Kalender"'], ['press {new}'], ['type {title} "Elternabend 3b"'], ['type {date} "18.03.2027"'], ['type {start} "19:30"'], ['type {place} "Raum 104"'], ['press {on}'], ['select {remind} "1 Tag vorher"'], ['press {save}'],
    ['done "The parents evening is in your calendar for the 18th of March at half past seven"'],
  ],
}
