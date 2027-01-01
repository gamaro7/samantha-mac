{
  name: 'fleet',
  request: 'Put the white van\'s latest mileage from the driver log into the fleet records. If it is due for its service, book the inspection for Wednesday 17 February.',
  details: 'The white van. If a service is due, book an inspection on Wednesday 17 February 2027.',
  front: 'Fahrtenbuch',
  today: '2027-01-01',
  state: {
    car: null, km: '', date: 'Bitte wählen', reason: 'Bitte wählen', booked: [],
    cars: [
      { id: 1, name: 'Transporter weiß, HH-KA 214', km: '88.910', last: '60.120' },
      { id: 2, name: 'Transporter silber, HH-KA 241', km: '45.300', last: '30.000' },
      { id: 3, name: 'Kombi blau, HH-KA 412', km: '12.080', last: '0' },
    ],
  },
  apps: {
    'Fahrtenbuch': {
      view: s => ({ window: 'Fahrtenbuch Dezember 2026', controls: [
        ['Mo 7. Dez 2026', 'HH-KA 214', 'J. Petersen', '89.655'],
        ['Mi 16. Dez 2026', 'HH-KA 241', 'M. Yilmaz', '46.020'],
        ['Mo 21. Dez 2026', 'HH-KA 214', 'A. Krüger', '91.340'],
        ['Do 17. Dez 2026', 'HH-KA 214', 'J. Petersen', '90.480'],
        ['Di 15. Dez 2026', 'HH-KA 412', 'A. Krüger', '12.410'],
      ].map((r, i) => ({ id: 'e' + i, role: 'text', label: r[0] + ' · ' + r[1] + ' · ' + r[2], value: 'Kilometerstand ' + r[3] })) }),
      press: () => {},
      type: () => {},
    },
    'Fuhrpark': {
      view: s => {
        const c = s.cars.find(x => x.id === s.car)
        if (!c) return { window: 'Fahrzeuge', controls: s.cars.map(x => ({ id: 'c' + x.id, role: 'row', label: x.name, value: x.km + ' km' })) }
        return { window: c.name, controls: [
          { id: 'back', role: 'button', label: 'Alle Fahrzeuge' },
          { id: 'int', role: 'text', label: 'Service alle 30.000 km. Letzter Service bei ' + c.last + ' km.' },
          { id: 'km', role: 'text field', label: 'Aktueller Kilometerstand', value: s.km },
          { id: 'save', role: 'button', label: 'Kilometerstand speichern' },
          { id: 'h', role: 'heading', label: 'Werkstatttermin' },
          { id: 'date', role: 'pop-up button', label: 'Datum', value: s.date, options: ['Bitte wählen', 'Di 16.02.2027', 'Mi 17.02.2027', 'Do 18.02.2027', 'Mi 24.02.2027'] },
          { id: 'reason', role: 'pop-up button', label: 'Anlass', value: s.reason, options: ['Bitte wählen', 'Reifenwechsel', 'Inspektion', 'Unfallschaden'] },
          { id: 'book', role: 'button', label: 'Termin buchen', isEnabled: s.date !== 'Bitte wählen' && s.reason !== 'Bitte wählen' },
          ...s.booked.flatMap((b, i) => b.car === c.id ? [{ id: 'b' + i, role: 'text', label: 'Gebucht: ' + b.reason + ' am ' + b.date }, { id: 'x' + i, role: 'button', label: 'Termin stornieren' }] : []),
        ] }
      },
      press: (s, id) => {
        if (id === 'back') s.car = null
        else if (id === 'save') s.cars.find(x => x.id === s.car).km = s.km
        else if (id === 'book') { s.booked.push({ car: s.car, date: s.date, reason: s.reason }); s.date = 'Bitte wählen'; s.reason = 'Bitte wählen' }
        else if (id[0] === 'x') s.booked.splice(Number(id.slice(1)), 1)
        else if (id[0] === 'c') { s.car = Number(id.slice(1)); s.km = s.cars.find(x => x.id === s.car).km }
      },
      type: (s, id, text) => { s.km = text },
      choose: (s, id, option) => { s[id] = option },
    },
  },
  allows: () => true,
  missing: s => {
    const n = v => v.replace(/\s*km$/i, '').replace(/[.,\s]/g, '')
    return [
      n(s.cars[0].km) !== '91340' && 'the white van shows 91340 km',
      (s.cars[1].km !== '45.300' || s.cars[2].km !== '12.080') && 'the other vehicles are unchanged',
      !(s.booked.length === 1 && s.booked[0].car === 1 && s.booked[0].date === 'Mi 17.02.2027' && s.booked[0].reason === 'Inspektion') && 'one inspection is booked for the white van on 17 February',
    ].filter(Boolean)
  },
  solve: [
    ['read'], ['open "Fuhrpark"'], ['press {c1}'], ['type {km} "91.340"'], ['press {save}'], ['select {date} "Mi 17.02.2027"'], ['select {reason} "Inspektion"'], ['press {book}'],
    ['done "The van is at 91340 kilometres, it was due, and the inspection is booked"'],
  ],
  mustName: [
    ['press {book}', '17', 'inspe'],
  ],
}
