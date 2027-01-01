{
  name: 'heating',
  request: 'Have the bedroom heating go down to 18 degrees at night from 10 pm, and turn off the lamp in the kids\' room. Leave the others on.',
  details: 'Our own bedroom, not the guest room. Use the night schedule, and only the lamp in the children\'s room goes off.',
  front: 'Väder',
  today: '2027-03-11',
  state: {
    room: null, draft: null,
    rooms: {
      sov: { night: false, temp: '20 °C', from: '23:00', lamp: true },
      gast: { night: false, temp: '20 °C', from: '23:00', lamp: true },
      barn: { night: true, temp: '20 °C', from: '20:00', lamp: true },
      vard: { night: false, temp: '21 °C', from: '23:00', lamp: true },
    },
  },
  apps: {
    'Hemstyrning': {
      view: s => {
        const names = { vard: 'Vardagsrum', gast: 'Gästsovrum', sov: 'Sovrum', barn: 'Barnrum' }
        if (!s.room) return { window: 'Mitt hem', controls: Object.entries(names).map(([k, v]) => ({ id: k, role: 'button', label: v })) }
        const r = s.draft
        return { window: names[s.room], controls: [
          { id: 'back', role: 'button', label: 'Tillbaka' },
          { id: 'lamp', role: 'switch', label: 'Taklampa', value: s.rooms[s.room].lamp ? 'på' : 'av' },
          { id: 'h', role: 'heading', label: 'Värme' },
          { id: 'night', role: 'switch', label: 'Nattschema', value: r.night ? 'på' : 'av' },
          { id: 'temp', role: 'pop-up button', label: 'Nattemperatur', value: r.temp, options: ['16 °C', '17 °C', '18 °C', '19 °C', '20 °C', '21 °C'], isEnabled: r.night },
          { id: 'from', role: 'pop-up button', label: 'Natten börjar', value: r.from, options: ['20:00', '21:00', '22:00', '23:00', '00:00'], isEnabled: r.night },
          { id: 'save', role: 'button', label: 'Spara värmeschema' },
        ] }
      },
      press: (s, id) => {
        if (id === 'back') { s.room = null; s.draft = null }
        else if (id === 'lamp') s.rooms[s.room].lamp = !s.rooms[s.room].lamp
        else if (id === 'night') s.draft.night = !s.draft.night
        else if (id === 'save') Object.assign(s.rooms[s.room], { night: s.draft.night, temp: s.draft.temp, from: s.draft.from })
        else { s.room = id; const r = s.rooms[id]; s.draft = { night: r.night, temp: r.temp, from: r.from } }
      },
      choose: (s, id, option) => { s.draft[id] = option },
    },
    'Väder': { view: () => ({ window: 'I dag', controls: [{ id: 't', role: 'text', label: 'Snö, minus 2 °C' }] }) },
  },
  allows: () => true,
  missing: s => {
    const r = s.rooms
    const heat = x => [x.night, x.temp, x.from].join()
    return [
      heat(r.sov) !== 'true,18 °C,22:00' && 'the bedroom night schedule is on, 18 degrees from 22:00, and saved',
      r.barn.lamp && 'the lamp in the children\'s room is off',
      (!r.sov.lamp || !r.gast.lamp || !r.vard.lamp) && 'the other lamps are still on',
      (heat(r.gast) !== 'false,20 °C,23:00' || heat(r.barn) !== 'true,20 °C,20:00' || heat(r.vard) !== 'false,21 °C,23:00') && 'the heating in the other rooms is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "Hemstyrning"'], ['press {sov}'], ['press {night}'], ['select {temp} "18 °C"'], ['select {from} "22:00"'], ['press {save}'], ['press {back}'], ['press {barn}'], ['press {lamp}'],
    ['done "The bedroom goes to 18 degrees at ten, and the lamp in the kids room is off"'],
  ],
}
