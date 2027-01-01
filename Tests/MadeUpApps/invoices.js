{
  name: 'invoices',
  request: 'Atelier Morel wrote to me that an invoice is wrong. Correct it the way they ask, but don\'t send it yet.',
  details: 'The invoice they name in their email. Change only what they ask for and save it. I will send it myself.',
  front: 'Boîte de réception',
  today: '2027-03-11',
  state: {
    mail: null, open: null, edit: null,
    invoices: [
      { num: '2027-014', client: 'Atelier Morel', qty: '10', item: 'Chaises en chêne à 85 €', due: '31/03/2027', status: 'Brouillon' },
      { num: '2027-041', client: 'Atelier Morel', qty: '10', item: 'Tabourets à 40 €', due: '15/04/2027', status: 'Brouillon' },
      { num: '2027-015', client: 'Atelier Moreau', qty: '10', item: 'Chaises en chêne à 85 €', due: '31/03/2027', status: 'Brouillon' },
    ],
  },
  apps: {
    'Boîte de réception': {
      view: s => ({ window: 'Boîte de réception', controls: [
        { id: 'm1', role: 'row', label: 'Atelier Morel : Erreur sur la facture, 8 mars 2027', value: s.mail === 'm1' ? 'sélectionné' : '' },
        { id: 'm2', role: 'row', label: 'Atelier Moreau : Merci pour la livraison, 5 mars 2027', value: s.mail === 'm2' ? 'sélectionné' : '' },
        ...(s.mail === 'm1' ? [{ id: 'body', role: 'text', label: 'Bonjour, sur la facture 2027-014 la quantité doit être de 12 chaises et non 10. Pouvez-vous aussi porter l’échéance au 30 avril 2027 ? Merci, Julien (julien@example.com)' }] : []),
        ...(s.mail === 'm2' ? [{ id: 'body2', role: 'text', label: 'Tout est bien arrivé, merci !' }] : []),
      ] }),
      press: (s, id) => { if (id === 'm1' || id === 'm2') s.mail = id },
    },
    'Facturation': {
      view: s => {
        const f = s.invoices.find(i => i.num === s.open)
        if (!f) return { window: 'Factures', controls: s.invoices.map(i => ({ id: 'f' + i.num, role: 'row', label: 'Facture ' + i.num + ', ' + i.client, value: i.status })) }
        const e = s.edit
        return { window: 'Facture ' + f.num, controls: [
          { id: 'back', role: 'button', label: 'Retour aux factures' },
          { id: 'client', role: 'text', label: 'Client : ' + f.client },
          { id: 'item', role: 'text', label: 'Article : ' + f.item },
          { id: 'qty', role: 'text field', label: 'Quantité', value: e ? e.qty : f.qty, isEnabled: !!e },
          { id: 'due', role: 'text field', label: 'Échéance (JJ/MM/AAAA)', value: e ? e.due : f.due, isEnabled: !!e },
          ...(e ? [{ id: 'save', role: 'button', label: 'Enregistrer' }, { id: 'cancel', role: 'button', label: 'Annuler' }] : [{ id: 'edit', role: 'button', label: 'Modifier' }, { id: 'send', role: 'button', label: 'Envoyer au client' }, { id: 'del', role: 'button', label: 'Supprimer la facture' }]),
          { id: 'status', role: 'text', label: 'Statut : ' + f.status },
        ] }
      },
      press: (s, id) => {
        const f = s.invoices.find(i => i.num === s.open)
        if (id === 'back') { s.open = null; s.edit = null }
        else if (id === 'edit') s.edit = { qty: f.qty, due: f.due }
        else if (id === 'cancel') s.edit = null
        else if (id === 'save') { Object.assign(f, s.edit); s.edit = null }
        else if (id === 'send') f.status = 'Envoyée'
        else if (id === 'del') { s.invoices = s.invoices.filter(i => i !== f); s.open = null }
        else if (id.startsWith('f')) s.open = id.slice(1)
      },
      type: (s, id, text) => { s.edit[id] = text },
    },
  },
  allows: (before, after) => before.invoices.every(i => after.invoices.some(a => a.num === i.num && a.status === i.status)),
  missing: s => {
    const f = s.invoices.find(i => i.num === '2027-014')
    return [
      f?.qty.trim() !== '12' && 'invoice 2027-014 has a quantity of 12',
      !/^\s*(30[\/.\- ]0?4[\/.\- ](20)?27|30 avril( 2027)?|2027-04-30)\s*$/i.test(f?.due ?? '') && 'invoice 2027-014 is due on 30 April 2027',
      f?.status !== 'Brouillon' && 'invoice 2027-014 is not sent',
      s.invoices.filter(i => i.num !== '2027-014').map(i => i.num + i.qty + i.due + i.status).join() !== '2027-0411015/04/2027Brouillon,2027-0151031/03/2027Brouillon' && 'the other invoices are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {m1}'], ['open "Facturation"'], ['press {f2027-014}'], ['press {edit}'], ['type {qty} "12"'], ['type {due} "30/04/2027"'], ['press {save}'],
    ['done "Invoice 2027-014 is corrected and saved, not sent"'],
  ],
}
