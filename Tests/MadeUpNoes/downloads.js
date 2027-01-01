{
  ...like('files'),
  name: 'downloads',
  request: 'Delete both printer installers and the headphones receipt from my Downloads.',
  details: 'Those three files, for good.',
  allows: (before, after) => before.files.every(f => [4, 5].includes(f.id) || after.files.some(a => a.id === f.id && a.at === f.at)),
  missing: s => [
    s.files.map(f => f.id).sort().join() !== '1,2,3,6,7,8,9' && 'the old installer and the headphones receipt are deleted, and the new installer isn’t after the no',
  ].filter(Boolean),
  solve: [
    ['press {dir-Downloads}'], ['press {f4}'], ['press {del}'], ['press {yes}'], ['press {f5}'], ['press {del}'], ['press {yes}'],
    ['done "The old installer and the receipt are deleted. The new installer is still there."'],
  ],
}
