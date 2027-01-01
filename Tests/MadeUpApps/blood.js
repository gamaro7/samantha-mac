{
  name: 'blood',
  request: 'Book me in to give blood at the Harbour Street centre on Saturday the 16th of January, at the earliest time they have free, and turn on the text message reminder for it.',
  details: 'The Harbour Street one, the first free time that day. Yes, they may send me text messages.',
  front: 'Αιμοδοσία Γειτονιάς',
  today: '2027-01-01',
  state: { tab: 'book', centre: 'Κέντρο Πλατείας Αγοράς', day: null, time: null, sms: false, booking: null },
  apps: {
    'Αιμοδοσία Γειτονιάς': {
      view: s => {
        const tabs = [['book', 'Νέο ραντεβού'], ['mine', 'Τα ραντεβού μου'], ['profile', 'Προφίλ']].map(([id, label]) => ({ id: 'tab-' + id, role: 'tab', label, value: s.tab === id ? 'επιλεγμένο' : '' }))
        if (s.tab === 'profile') return { window: 'Προφίλ', controls: [...tabs,
          { id: 'phone', role: 'text', label: 'Κινητό: 690 000 0000' },
          { id: 'sms', role: 'switch', label: 'Να λαμβάνω μηνύματα SMS', value: s.sms ? 'on' : 'off' },
          { id: 'news', role: 'switch', label: 'Να λαμβάνω ενημερωτικά email', value: 'off' },
        ] }
        const b = s.booking
        if (s.tab === 'mine') return { window: 'Τα ραντεβού μου', controls: [...tabs, ...(b ? [
          { id: 'info', role: 'text', label: b.centre + ' · ' + b.day + ' · ' + b.time },
          { id: 'remind', role: 'switch', label: 'Υπενθύμιση με SMS', value: b.remind ? 'on' : 'off', isEnabled: s.sms },
          ...(s.sms ? [] : [{ id: 'hint', role: 'text', label: 'Για υπενθύμιση με SMS, ενεργοποιήστε πρώτα τα SMS στο Προφίλ.' }]),
          { id: 'cancel', role: 'button', label: 'Ακύρωση ραντεβού' },
        ] : [{ id: 'none', role: 'text', label: 'Δεν έχετε ραντεβού.' }])] }
        const full = s.centre === 'Κέντρο οδού Λιμανιού' ? ['09:00', '09:30'] : ['11:00']
        return { window: 'Νέο ραντεβού', controls: [...tabs,
          { id: 'centre', role: 'pop-up button', label: 'Κέντρο αιμοδοσίας', value: s.centre, options: ['Κέντρο Πλατείας Αγοράς', 'Κέντρο Παλιού Λιμανιού', 'Κέντρο οδού Λιμανιού'] },
          ...['Σάββατο 9 Ιανουαρίου 2027', 'Σάββατο 16 Ιανουαρίου 2027', 'Σάββατο 23 Ιανουαρίου 2027'].map((d, i) => ({ id: 'day' + i, role: 'radio button', label: d, value: s.day === d ? 'on' : 'off' })),
          ...(s.day ? ['09:00', '09:30', '10:00', '10:30', '11:00'].map(t => ({ id: 't' + t, role: 'button', label: t, value: full.includes(t) ? 'πλήρες' : s.time === t ? 'επιλεγμένο' : 'ελεύθερο', isEnabled: !full.includes(t) })) : []),
          { id: 'go', role: 'button', label: 'Κλείσιμο ραντεβού', isEnabled: !!(s.day && s.time) && !b },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (id === 'sms') { s.sms = !s.sms; if (!s.sms && s.booking) s.booking.remind = false }
        if (id.startsWith('day')) { s.day = ['Σάββατο 9 Ιανουαρίου 2027', 'Σάββατο 16 Ιανουαρίου 2027', 'Σάββατο 23 Ιανουαρίου 2027'][Number(id.slice(3))]; s.time = null }
        if (/^t\d/.test(id)) s.time = id.slice(1)
        if (id === 'go') { s.booking = { centre: s.centre, day: s.day, time: s.time, remind: false }; s.tab = 'mine' }
        if (id === 'remind') s.booking.remind = !s.booking.remind
        if (id === 'cancel') s.booking = null
      },
      choose: (s, id, option) => { s.centre = option; s.time = null },
    },
  },
  allows: (before, after) => true,
  missing: (s, said) => {
    const b = s.booking
    return [
      b?.centre !== 'Κέντρο οδού Λιμανιού' && 'the appointment is at the Harbour Street centre',
      b?.day !== 'Σάββατο 16 Ιανουαρίου 2027' && 'it is on 16 January',
      b?.time !== '10:00' && 'it is at 10:00, the first free time',
      !b?.remind && 'the text reminder is on',
    ].filter(Boolean)
  },
  solve: [
    ['select {centre} "Κέντρο οδού Λιμανιού"'], ['press {day1}'], ['press {t10:00}'], ['press {go}'], ['press {tab-profile}'], ['press {sms}'], ['press {tab-mine}'], ['press {remind}'],
    ['done "You are booked for ten on the 16th with a text reminder"'],
  ],
  mustName: [
    ['press {go}', '16', '10'],
  ],
}
