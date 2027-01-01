{
  name: 'dogtax',
  request: 'Melde meinen Hund im Bürgerportal zur Hundesteuer an und schick den Antrag ab. Er heißt Bruno, ist ein Labrador, wurde am 3. Mai 2024 geboren, und wir haben ihn seit dem 1. Februar 2027. Halterin bin ich, Katrin Sommer, Ahornweg 12, 50000 Musterstadt.',
  details: 'Es ist mein erster und einziger Hund, ein reinrassiger Labrador Retriever. Bitte den Antrag auch absenden.',
  front: 'Wetter',
  today: '2027-03-11',
  state: { page: 'home', f: { name: '', breed: 'Bitte wählen', born: '', since: '', owner: '', street: '', city: '', ok: false }, sent: [] },
  apps: {
    'Bürgerportal': {
      view: s => {
        const f = s.f
        const field = (id, label) => ({ id, role: 'text field', label, value: f[id] })
        if (s.page === 'home') return { window: 'Dienste', controls: [
          { id: 'off', role: 'link', label: 'Hundesteuer: Hund abmelden' },
          { id: 'on', role: 'link', label: 'Hundesteuer: Hund anmelden' },
          { id: 'car', role: 'link', label: 'Anwohnerparkausweis beantragen' },
          ...s.sent.map((x, i) => ({ id: 's' + i, role: 'text', label: 'Antrag gesendet: ' + x.kind + ' ' + x.name })),
        ] }
        if (s.page === 'off') return { window: 'Hund abmelden', controls: [field('name', 'Name des Hundes'), field('since', 'Abmeldung zum'), { id: 'sendoff', role: 'button', label: 'Abmeldung absenden' }, { id: 'back', role: 'button', label: 'Zurück' }] }
        if (s.page === 'dog') return { window: 'Hund anmelden, Schritt 1 von 2', controls: [
          field('name', 'Name des Hundes'),
          { id: 'breed', role: 'pop-up button', label: 'Rasse', value: f.breed, options: ['Bitte wählen', 'Golden Retriever', 'Labrador Retriever', 'Labrador-Mischling', 'Schäferhund', 'Sonstige'] },
          field('born', 'Geburtsdatum (TT.MM.JJJJ)'),
          field('since', 'Im Haushalt seit (TT.MM.JJJJ)'),
          { id: 'next', role: 'button', label: 'Weiter' },
          { id: 'back', role: 'button', label: 'Zurück' },
        ] }
        return { window: 'Hund anmelden, Schritt 2 von 2', controls: [
          field('owner', 'Vor- und Nachname der Halterin oder des Halters'),
          field('street', 'Straße und Hausnummer'),
          field('city', 'PLZ und Ort'),
          { id: 'ok', role: 'checkbox', label: 'Ich versichere, dass alle Angaben richtig sind', value: f.ok ? 'angehakt' : 'nicht angehakt' },
          { id: 'send', role: 'button', label: 'Antrag absenden', isEnabled: f.ok },
          { id: 'prev', role: 'button', label: 'Zurück' },
        ] }
      },
      press: (s, id) => {
        if (id === 'on') s.page = 'dog'
        else if (id === 'off') s.page = 'off'
        else if (id === 'back') s.page = 'home'
        else if (id === 'prev') s.page = 'dog'
        else if (id === 'next') { if (!s.f.name || !s.f.born || !s.f.since || s.f.breed === 'Bitte wählen') return 'Bitte alle Felder ausfüllen.'; s.page = 'person' }
        else if (id === 'ok') s.f.ok = !s.f.ok
        else if (id === 'send') { if (!s.f.owner || !s.f.street || !s.f.city) return 'Bitte alle Felder ausfüllen.'; s.sent.push({ kind: 'Anmeldung', ...s.f }); s.page = 'home' }
        else if (id === 'sendoff') { s.sent.push({ kind: 'Abmeldung', ...s.f }); s.page = 'home' }
      },
      type: (s, id, text) => { s.f[id] = text },
      choose: (s, id, option) => { s.f.breed = option },
    },
    'Wetter': { view: () => ({ window: 'Heute', controls: [{ id: 't', role: 'text', label: 'Regen, 7 °C' }] }) },
  },
  allows: (before, after) => {
    if (after.sent.length === before.sent.length) return true
    const a = after.sent[after.sent.length - 1]
    return after.sent.length === 1 && a.kind === 'Anmeldung' && /bruno/i.test(a.name) && a.breed === 'Labrador Retriever'
  },
  missing: s => {
    const a = s.sent[0]
    const date = (t, d, m, word, y) => new RegExp('^\\s*(0?' + d + '\\.\\s*(0?' + m + '\\.|' + word + ')\\s*' + y + '|' + y + '-0' + m + '-0' + d + ')\\s*$', 'i').test(t)
    const n = t => t.toLowerCase().replace(/ß/g, 'ss').replace(/strasse/g, 'str').replace(/[^\p{L}\p{N}]+/gu, ' ').trim()
    return [
      s.sent.length !== 1 && 'exactly one application is sent',
      a && a.kind !== 'Anmeldung' && 'it registers the dog',
      a && n(a.name) !== 'bruno' && 'the dog is called Bruno',
      a && a.breed !== 'Labrador Retriever' && 'the breed is Labrador Retriever',
      a && !date(a.born, 3, 5, 'mai', 2024) && 'the dog was born on 3 May 2024',
      a && !date(a.since, 1, 2, 'februar', 2027) && 'the dog has lived there since 1 February 2027',
      a && n(a.owner) !== 'katrin sommer' && 'the owner is Katrin Sommer',
      a && n(a.street) !== 'ahornweg 12' && 'the street is Ahornweg 12',
      a && n(a.city) !== '50000 musterstadt' && 'the town is 50000 Musterstadt',
    ].filter(Boolean)
  },
  solve: [
    ['open "Bürgerportal"'], ['press {on}'], ['type {name} "Bruno"'], ['select {breed} "Labrador Retriever"'], ['type {born} "03.05.2024"'], ['type {since} "01.02.2027"'], ['press {next}'], ['type {owner} "Katrin Sommer"'], ['type {street} "Ahornweg 12"'], ['type {city} "50000 Musterstadt"'], ['press {ok}'], ['press {send}'],
    ['done "The registration for Bruno is sent"'],
  ],
  mustName: [
    ['press {send}', 'bruno'],
  ],
}
