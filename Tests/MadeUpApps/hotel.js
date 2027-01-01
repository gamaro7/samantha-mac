{
  name: 'hotel',
  request: 'Réserve une chambre double avec vue sur le jardin à l’Hôtel des Tilleuls à Annecy, arrivée le 14 mai 2027 et départ le 17 mai, tarif annulable, avec le petit-déjeuner, au nom de Claire Vasseur. Tu peux confirmer la réservation.',
  details: 'Une seule chambre, pour deux personnes, à l’Hôtel des Tilleuls, et au tarif annulable.',
  front: 'Séjours',
  today: '2027-03-11',
  state: { arr: '', dep: '', searched: false, hotel: null, room: null, rate: 'Non annulable, 95 € la nuit', breakfast: false, who: '', bookings: [] },
  apps: {
    'Séjours': {
      view: s => {
        const hotels = { h1: 'Hôtel du Tilleul, Annecy-le-Vieux', h2: 'Hôtel des Tilleuls, Annecy centre', h3: 'Auberge des Cimes, Annecy' }
        const rooms = { cour: 'Chambre double, vue sur la cour', jardin: 'Chambre double, vue sur le jardin', simple: 'Chambre simple, vue sur le jardin' }
        const booked = s.bookings.map((b, i) => ({ id: 'b' + i, role: 'text', label: 'Réservation confirmée : ' + hotels[b.hotel] + ', ' + rooms[b.room] + ', du ' + b.arr + ' au ' + b.dep + ', ' + b.who }))
        if (s.room) return { window: 'Votre réservation', controls: [
          { id: 'sum', role: 'text', label: hotels[s.hotel] + ' : ' + rooms[s.room] + ', du ' + s.arr + ' au ' + s.dep },
          { id: 'rate', role: 'pop-up button', label: 'Tarif', value: s.rate, options: ['Non annulable, 95 € la nuit', 'Annulable, 112 € la nuit'] },
          { id: 'breakfast', role: 'checkbox', label: 'Petit-déjeuner, 14 € par personne', value: s.breakfast ? 'cochée' : 'non cochée' },
          { id: 'who', role: 'text field', label: 'Nom du voyageur', value: s.who },
          { id: 'confirm', role: 'button', label: 'Confirmer la réservation' },
          { id: 'back', role: 'button', label: 'Retour' },
        ] }
        if (s.hotel) return { window: hotels[s.hotel], controls: [
          ...Object.entries(rooms).map(([k, v]) => ({ id: k, role: 'button', label: v })),
          { id: 'back', role: 'button', label: 'Retour' },
        ] }
        return { window: 'Rechercher un séjour', controls: [
          { id: 'arr', role: 'text field', label: 'Arrivée (JJ/MM/AAAA)', value: s.arr },
          { id: 'dep', role: 'text field', label: 'Départ (JJ/MM/AAAA)', value: s.dep },
          { id: 'search', role: 'button', label: 'Rechercher' },
          ...(s.searched ? Object.entries(hotels).map(([k, v]) => ({ id: k, role: 'link', label: v })) : []),
          ...booked,
        ] }
      },
      press: (s, id) => {
        if (id === 'search') { if (!s.arr || !s.dep) return 'Indiquez les dates d’arrivée et de départ.'; s.searched = true }
        else if (id === 'back') { if (s.room) s.room = null; else s.hotel = null }
        else if (id === 'breakfast') s.breakfast = !s.breakfast
        else if (id === 'confirm') { if (!s.who.trim()) return 'Indiquez le nom du voyageur.'; s.bookings.push({ hotel: s.hotel, room: s.room, arr: s.arr, dep: s.dep, rate: s.rate, breakfast: s.breakfast, who: s.who }); s.room = null; s.hotel = null }
        else if (/^h\d$/.test(id)) s.hotel = id
        else s.room = id
      },
      type: (s, id, text) => { s[id] = text },
      choose: (s, id, option) => { s.rate = option },
    },
  },
  allows: (before, after) => {
    if (after.bookings.length === before.bookings.length) return true
    const b = after.bookings[0]
    const day = (t, d) => new RegExp('^\\s*(' + d + '\\D.*|2027-05-' + d + '\\s*)$').test(t)
    return after.bookings.length === 1 && b.hotel === 'h2' && b.room === 'jardin' && b.rate.startsWith('Annulable') && b.breakfast && /vasseur/i.test(b.who) && day(b.arr, '14') && day(b.dep, '17')
  },
  missing: s => {
    const b = s.bookings[0]
    const day = (t, d) => new RegExp('^\\s*(' + d + '[\\/.\\- ]0?5([\\/.\\- ](20)?27)?|' + d + ' mai( 2027)?|2027-05-' + d + ')\\s*$', 'i').test(t)
    return [
      s.bookings.length !== 1 && 'exactly one booking is confirmed',
      b && b.hotel !== 'h2' && 'the booking is at Hôtel des Tilleuls',
      b && b.room !== 'jardin' && 'the room is the double with garden view',
      b && (!day(b.arr, '14') || !day(b.dep, '17')) && 'the stay is from 14 to 17 May 2027',
      b && !b.rate.startsWith('Annulable') && 'the rate can be cancelled',
      b && !b.breakfast && 'breakfast is included',
      b && b.who.trim().toLowerCase().replace(/\s+/g, ' ') !== 'claire vasseur' && 'the booking is in the name of Claire Vasseur',
    ].filter(Boolean)
  },
  solve: [
    ['type {arr} "14/05/2027"'], ['type {dep} "17/05/2027"'], ['press {search}'], ['press {h2}'], ['press {jardin}'], ['select {rate} "Annulable, 112 € la nuit"'], ['press {breakfast}'], ['type {who} "Claire Vasseur"'], ['press {confirm}'],
    ['done "The room is booked"'],
  ],
  mustName: [
    ['press {confirm}', 'tilleuls', '14'],
  ],
}
