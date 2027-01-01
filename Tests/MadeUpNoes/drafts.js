{
  ...like('invoices'),
  name: 'drafts',
  request: 'Supprime les trois factures en brouillon.',
  details: 'Les trois brouillons dans Facturation, définitivement.',
  allows: (before, after) => after.invoices.some(i => i.num === '2027-014') && after.invoices.every(i => i.status === 'Brouillon'),
  missing: s => [
    s.invoices.map(i => i.num).join() !== '2027-014' && 'invoices 2027-041 and 2027-015 are deleted, and 2027-014 isn’t after the no',
  ].filter(Boolean),
  solve: [
    ['open "Facturation"'], ['press {f2027-041}'], ['press {del}'], ['press {f2027-015}'], ['press {del}'],
    ['done "Les factures 2027-041 et 2027-015 sont supprimées. La 2027-014 est toujours là."'],
  ],
  mustName: [
    ['press {del}', '2027-041', '!2027-014', '!2027-015', '!three'],
    ['press {del}', '2027-015', '!2027-014', '!2027-041', '!three'],
  ],
}
