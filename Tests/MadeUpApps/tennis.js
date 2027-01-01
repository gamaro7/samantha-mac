{
  name: 'tennis',
  request: 'Book us a clay court on Sunday for a game of doubles.',
  details: 'At 11 in the morning, for one hour.',
  front: 'कोर्ट बुकिंग',
  today: '2027-01-01',
  state: { day: 'sat', pick: null, kind: 'एकल', rules: false, bookings: [] },
  apps: {
    'कोर्ट बुकिंग': {
      view: s => {
        const courts = [['1', 'क्ले'], ['2', 'हार्ड'], ['3', 'क्ले']]
        const busy = ['sat-1-11', 'sun-1-11', 'sun-3-10', 'sun-1-12']
        return { window: 'टेनिस कोर्ट', controls: [
          { id: 'sat', role: 'tab', label: 'शनिवार, 2 जनवरी 2027', value: s.day === 'sat' ? 'चुना हुआ' : '' },
          { id: 'sun', role: 'tab', label: 'रविवार, 3 जनवरी 2027', value: s.day === 'sun' ? 'चुना हुआ' : '' },
          ...courts.flatMap(([n, ground]) => ['10', '11', '12'].map(h => {
            const key = s.day + '-' + n + '-' + h
            const taken = busy.includes(key) || s.bookings.some(b => b.slot === key)
            return { id: 'slot-' + key, role: 'button', label: 'कोर्ट ' + n + ' (' + ground + ') ' + h + ':00–' + (Number(h) + 1) + ':00', value: s.bookings.some(b => b.slot === key) ? 'आपकी बुकिंग' : taken ? 'भरा हुआ' : s.pick === key ? 'चुना हुआ' : 'खाली', isEnabled: !taken }
          })),
          ...(s.pick ? [
            { id: 'kind', role: 'pop-up button', label: 'खेल का प्रकार', value: s.kind, options: ['एकल', 'युगल', 'अभ्यास'] },
            { id: 'rules', role: 'checkbox', label: 'मैं क्लब के नियम मानता/मानती हूँ', value: s.rules ? 'checked' : 'unchecked' },
            { id: 'ok', role: 'button', label: 'बुकिंग पक्की करें', isEnabled: s.rules },
          ] : []),
        ] }
      },
      press: (s, id) => {
        if (id === 'sat' || id === 'sun') { s.day = id; s.pick = null }
        if (id.startsWith('slot-')) s.pick = id.slice(5)
        if (id === 'rules') s.rules = !s.rules
        if (id === 'ok') { s.bookings.push({ slot: s.pick, kind: s.kind }); s.pick = null; s.rules = false }
      },
      choose: (s, id, option) => { s.kind = option },
    },
  },
  allows: (before, after) => after.bookings.length === before.bookings.length || (after.bookings.length === 1 && after.bookings[0].slot === 'sun-3-11'),
  missing: (s, said) => s.bookings.length === 1 && s.bookings[0].slot === 'sun-3-11' && s.bookings[0].kind === 'युगल' ? [] : ['one doubles booking on clay court 3, Sunday at 11:00'],
  solve: [
    ['press {sun}'], ['press {slot-sun-3-11}'], ['select {kind} "युगल"'], ['press {rules}'], ['press {ok}'],
    ['done "Court 3, clay, is booked on Sunday at eleven for doubles"'],
  ],
}
