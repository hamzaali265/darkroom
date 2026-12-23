/// One exposure on the roll.
class Exposure {
  const Exposure(this.asset, this.caption);
  final String asset;
  final String caption;
}

const roll = <Exposure>[
  Exposure('assets/photos/306.jpg', 'Pond, after the rain'),
  Exposure('assets/photos/124.jpg', 'Red boat, nobody home'),
  Exposure('assets/photos/322.jpg', 'The short way back'),
  Exposure('assets/photos/133.jpg', 'His and hers'),
  Exposure('assets/photos/419.jpg', 'We took the second tram'),
  Exposure('assets/photos/308.jpg', 'Wash day'),
  Exposure('assets/photos/401.jpg', 'Up before breakfast'),
  Exposure('assets/photos/164.jpg', 'Canal, low sun'),
  Exposure('assets/photos/76.jpg', 'Still where we left it'),
  Exposure('assets/photos/402.jpg', 'Last light on the cobbles'),
];

/// Already stuck in the book when it is first opened.
const keepsakes = <Exposure>[
  Exposure('assets/photos/392.jpg', 'First evening'),
  Exposure('assets/photos/360.jpg', 'From the front step'),
];

const allExposures = <Exposure>[...roll, ...keepsakes];
