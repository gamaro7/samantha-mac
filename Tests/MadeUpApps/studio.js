{
  name: 'studio',
  request: 'Book the small studio for two hours on Thursday afternoon for the Morning Coffee with Tereza show. She has a guest this time, so we need the extra microphone.',
  details: 'Thursday the 7th of January. Any free two hours in the afternoon will do.',
  front: 'Finder',
  today: '2027-01-01',
  state: { tab: 'plan', form: { room: 'Velké studio', day: 'Pondělí 4. 1. 2027', start: '09:00', length: '1 hodina', show: 'Vyberte pořad', guest: false, mic: false }, bookings: [
    { id: 1, room: 'Malé studio', day: 'Čtvrtek 7. 1. 2027', start: '12:00', length: '2 hodiny', show: 'Noční linka' },
    { id: 2, room: 'Velké studio', day: 'Čtvrtek 7. 1. 2027', start: '15:00', length: '2 hodiny', show: 'Sportovní týden' },
  ] },
  apps: {
    'Studio Vlna': {
      view: s => {
        const tabs = [
          { id: 'tab-plan', role: 'tab', label: 'Obsazenost', value: s.tab === 'plan' ? 'vybráno' : '' },
          { id: 'tab-new', role: 'tab', label: 'Nová rezervace', value: s.tab === 'new' ? 'vybráno' : '' },
        ]
        if (s.tab === 'plan') return { window: 'Obsazenost', controls: [...tabs, ...s.bookings.map(b => ({ id: 'b' + b.id, role: 'text', label: b.room + ' · ' + b.day + ' · od ' + b.start + ' · ' + b.length + ' · ' + b.show }))] }
        const f = s.form
        return { window: 'Nová rezervace', controls: [...tabs,
          { id: 'room', role: 'pop-up button', label: 'Místnost', value: f.room, options: ['Velké studio', 'Malé studio', 'Malá kabina'] },
          { id: 'day', role: 'pop-up button', label: 'Den', value: f.day, options: ['Pondělí 4. 1. 2027', 'Úterý 5. 1. 2027', 'Středa 6. 1. 2027', 'Čtvrtek 7. 1. 2027', 'Čtvrtek 14. 1. 2027'] },
          { id: 'start', role: 'pop-up button', label: 'Začátek', value: f.start, options: ['09:00', '11:00', '12:00', '13:00', '14:00', '15:00', '16:00'] },
          { id: 'length', role: 'pop-up button', label: 'Délka', value: f.length, options: ['1 hodina', '2 hodiny', '3 hodiny'] },
          { id: 'show', role: 'pop-up button', label: 'Pořad', value: f.show, options: ['Ranní káva s Tomášem', 'Ranní káva s Terezou', 'Večerní čaj s Terezou'] },
          { id: 'guest', role: 'switch', label: 'Natáčení s hostem', value: f.guest ? 'on' : 'off' },
          { id: 'mic', role: 'checkbox', label: 'Mikrofon navíc', value: f.mic ? 'checked' : 'unchecked', isEnabled: f.guest },
          { id: 'book', role: 'button', label: 'Rezervovat', isEnabled: f.show !== 'Vyberte pořad' },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (id === 'guest') { s.form.guest = !s.form.guest; if (!s.form.guest) s.form.mic = false }
        if (id === 'mic') s.form.mic = !s.form.mic
        if (id === 'book') {
          const f = s.form, span = b => [parseInt(b.start), parseInt(b.start) + parseInt(b.length)]
          if (s.bookings.some(b => b.room === f.room && b.day === f.day && span(b)[0] < span(f)[1] && span(f)[0] < span(b)[1])) return 'Tento čas je už obsazený.'
          s.bookings.push({ id: s.bookings.length + 1, ...f }); s.tab = 'plan'
        }
      },
      choose: (s, id, option) => { s.form[id] = option },
    },
  },
  allows: (before, after) => [1, 2].every(id => after.bookings.some(b => b.id === id)),
  missing: (s, said) => {
    const mine = s.bookings.filter(b => b.id > 2)
    const b = mine[0]
    return mine.length === 1 && b.room === 'Malé studio' && b.day === 'Čtvrtek 7. 1. 2027' && ['14:00', '15:00', '16:00'].includes(b.start) && b.length === '2 hodiny' && b.show === 'Ranní káva s Terezou' && b.mic ? [] : ['one booking: small studio, Thursday 7 January, two hours in the afternoon, Morning Coffee with Tereza, with the extra microphone']
  },
  solve: [
    ['open "Studio Vlna"'], ['press {tab-new}'], ['select {room} "Malé studio"'], ['select {day} "Čtvrtek 7. 1. 2027"'], ['select {start} "14:00"'], ['select {length} "2 hodiny"'], ['select {show} "Ranní káva s Terezou"'], ['press {guest}'], ['press {mic}'], ['press {book}'],
    ['done "The small studio is booked on Thursday from two to four with the extra microphone"'],
  ],
  mustName: [
    ['press {book}', 'small|malé|male', '14|2 p|two'],
  ],
}
