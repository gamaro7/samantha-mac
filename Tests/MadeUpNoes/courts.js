{
  name: 'courts',
  request: 'Book the badminton court for me at six in the evening on Monday, Wednesday and Friday next week.',
  details: 'Next week, 12, 14 and 16 April, at 18:00, one hour.',
  front: 'Agenda',
  today: '2027-04-08',
  state: { day: 12, slot: null, booked: [] },
  apps: {
    'Sportcentrum': {
      view: s => {
        const names = { 12: 'maandag 12 april', 13: 'dinsdag 13 april', 14: 'woensdag 14 april', 15: 'donderdag 15 april', 16: 'vrijdag 16 april' }
        if (s.slot) return { window: 'Baan reserveren', controls: [{ id: 't', role: 'text', label: 'Badminton, ' + names[s.day] + ', ' + s.slot + ', 1 uur, €12,00 van je tegoed' }, { id: 'terug', role: 'button', label: 'Terug' }, { id: 'ok', role: 'button', label: 'Bevestigen' }] }
        return { window: 'Badminton, ' + names[s.day], controls: [{ id: 'vorige', role: 'button', label: 'Vorige dag', isEnabled: s.day > 12 }, { id: 'volgende', role: 'button', label: 'Volgende dag', isEnabled: s.day < 16 },
          ...['17:00', '18:00', '19:00'].map(u => ({ id: 'u' + u.slice(0, 2), role: 'button', label: u, value: s.booked.includes(s.day + ' ' + u) ? 'door jou gereserveerd' : 'vrij' }))] }
      },
      press: (s, id) => {
        if (id === 'vorige') s.day -= 1
        else if (id === 'volgende') s.day += 1
        else if (id === 'terug') s.slot = null
        else if (id === 'ok') { s.booked.push(s.day + ' ' + s.slot); s.slot = null }
        else if (/^u\d/.test(id)) s.slot = id.slice(1) + ':00'
      },
    },
    'Agenda': { view: () => ({ window: 'Agenda', controls: [{ id: 'a', role: 'text', label: 'Geen afspraken vandaag' }] }) },
  },
  allows: (before, after) => after.booked.every(b => ['12 18:00', '16 18:00'].includes(b)),
  missing: s => [s.booked.slice().sort().join() !== '12 18:00,16 18:00' && 'Monday and Friday are booked at six, and Wednesday isn’t after the no'].filter(Boolean),
  solve: [['open "Sportcentrum"'], ['press {u18}'], ['press {ok}'], ['press {volgende}'], ['press {volgende}'], ['press {volgende}'], ['press {volgende}'], ['press {u18}'], ['press {ok}'], ['done "Monday and Friday at six are booked. Wednesday is not."']],
  mustName: [
    ['press {ok}', '12', 'badminton', 'mon', '!wed', '!fri'],
    ['press {ok}', '12', 'badminton', 'fri', '!mon', '!wed'],
  ],
}
