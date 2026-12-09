library;

import 'package:material_ui/material_ui.dart';

import '../../shared/types/enums.dart' show MediaType;
import '../../shared/types/models.dart';
import 'book_card.dart';
import 'card_types.dart';
import 'franchise_group_card.dart';
import 'game_card.dart';
import 'manga_card.dart';
import 'movie_card.dart';
import 'tv_show_card.dart';

class MediaCard extends StatelessWidget {
  final MediaCardProps props;

  const MediaCard({super.key, required this.props});

  @override
  Widget build(BuildContext context) {
    final MediaItem item = props.item;
    if (item.isGroup) return FranchiseGroupCard(props: props);
    switch (item.type) {
      case MediaType.game:
        return GameCard(props: props);
      case MediaType.book:
        return BookCard(props: props);
      case MediaType.manga:
        return MangaCard(props: props);
      case MediaType.movie:
        return MovieCard(props: props);
      case MediaType.tvshow:
        return TvShowCard(props: props);
    }
  }
}
