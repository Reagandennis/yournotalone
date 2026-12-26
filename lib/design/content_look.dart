import '../discover/content_index.dart';
import 'tokens.dart';

/// The pillar a piece of content belongs to, so it wears that pillar's
/// colour wherever it is shown: meditations and breathing are Meditate,
/// sounds and reads Wellbeing, writing and thought tools Journal & mood,
/// and anything for urges Recovery.
Pillar pillarOf(ContentItem item) => switch (item.kind) {
  ContentKind.breathing || ContentKind.meditation => Pillar.meditate,
  ContentKind.sound => Pillar.wellbeing,
  ContentKind.prompt => Pillar.journal,
  ContentKind.recovery => Pillar.recovery,
  ContentKind.tool || ContentKind.lesson =>
    item.needs.contains(Need.urges)
        ? Pillar.recovery
        : item.needs.contains(Need.sleep) ||
              item.needs.contains(Need.stressed) ||
              item.needs.contains(Need.focus)
        ? Pillar.wellbeing
        : Pillar.journal,
};

/// The pillar most of what answers [need] lives in: the colour of a course
/// or a list that is about that one need.
Pillar pillarOfNeed(Need need) => switch (need) {
  Need.urges => Pillar.recovery,
  Need.sleep || Need.stressed || Need.focus => Pillar.wellbeing,
  Need.anxious || Need.panic || Need.angry => Pillar.meditate,
  Need.low || Need.motivation || Need.reflect || Need.good => Pillar.journal,
};
