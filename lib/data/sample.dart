import 'package:material_ui/material_ui.dart';

/// The four cover treatments used by the Stitch library cards.
enum CoverStyle { reading, article, epub, practice }

/// Seeded demo content mirroring the Stitch screens. Document text stays
/// Vietnamese in every UI language.
class Book {
  const Book({
    required this.title,
    required this.author,
    required this.badge,
    required this.meta,
    required this.metaIcon,
    required this.style,
    this.progress = 0,
    this.duration = '',
    this.centerTag = '',
    this.trailingIcon,
    this.favorite = false,
  });

  final String title;
  final String author;
  final String badge;
  final String meta;
  final IconData metaIcon;
  final CoverStyle style;
  final double progress;
  final String duration;
  final String centerTag;
  final IconData? trailingIcon;
  final bool favorite;
}

class HistoryEntry {
  const HistoryEntry({required this.excerpt, required this.timestamp});

  final String excerpt;
  final String timestamp;
}

class SampleData {
  static const String articleTitle = 'Tôi buồn vì cả hai con đều đổ vỡ hôn nhân';

  static const String articleBody = '''
Tôi buồn vì cả hai con đều đổ vỡ hôn nhân
Tôi thường xuyên mất ngủ, nghĩ ngợi không biết vợ chồng mình đã thiếu sót ở đâu trong quá trình nuôi dạy con.

Vợ chồng tôi đều đã nghỉ hưu, có hai con, một trai, một gái. Trước đây, tôi từng rất tự hào vì các con ngoan ngoãn, học hành đến nơi đến chốn, có công việc ổn định, lập gia đình ở độ tuổi phù hợp. Nào ngờ đến tuổi đáng lẽ được an hưởng tuổi già, vợ chồng tôi lại phải chứng kiến cảnh cả hai con lần lượt đổ vỡ hôn nhân. Con gái lớn của tôi ly hôn cách đây ba năm vì chồng ngoại tình. Hai mẹ con cháu dọn về sống cùng chúng tôi. Con trai tôi năm nay 33 tuổi, kết hôn được sáu năm, có con trai năm tuổi. Vợ chồng chúng thường xuyên bất đồng về chuyện tiền bạc, chăm sóc con cái, lâu dần tình cảm nguội lạnh. Mới đây, hai đứa đã hoàn tất thủ tục ly hôn, cháu nội ở với mẹ. Vợ chồng tôi sống với nhau hơn 40 năm, cũng từng trải qua những giai đoạn khó khăn, cãi vã tưởng chừng không thể tiếp tục chung sống. Tuy nhiên, mỗi người nhường nhịn một chút rồi cũng qua. Tôi từng khuyên các con như vậy nhưng chúng bảo quan niệm về hôn nhân của thế hệ chúng tôi đã khác.

Giờ đây, mỗi lần nhìn cháu ngoại háo hức chờ bố đến đón cuối tuần, hay nghe cháu nội gọi điện hỏi bao giờ bố về nhà, tôi lại thấy thương các cháu vô cùng. Tôi thường xuyên mất ngủ, nghĩ ngợi không biết vợ chồng mình đã thiếu sót ở đâu trong quá trình nuôi dạy con. Nhiều hôm đi tập thể dục, nghe bạn bè cùng tuổi kể chuyện con cái đưa cả gia đình đi du lịch, tôi không khỏi chạnh lòng. Chồng động viên tôi rằng các con trưởng thành rồi, có cuộc đời riêng, mình không nên mãi phiền muộn. Tôi biết cứ buồn cũng chẳng thay đổi được gì nhưng thực sự chưa thể thoát khỏi tâm trạng này. Hôm nay nghỉ lễ, bạn bè đăng ảnh gia đình sum vầy, tôi lại thấy chạnh lòng vô cùng. Chẳng biết mình gây nghiệp gì mà con cái đều không được yên bề gia thất như vậy.
''';

  static const List<Book> books = [
    Book(
      title: 'Chess Game-v4',
      author: 'Unknown author',
      badge: 'Reading',
      meta: '1 chapter',
      metaIcon: Icons.menu_book,
      style: CoverStyle.reading,
      progress: 0.20,
      duration: '12m left',
      centerTag: 'HTML',
      trailingIcon: Icons.more_vert,
    ),
    Book(
      title: 'Văn hóa Việt Nam',
      author: 'Tin Tức 24/11',
      badge: 'Article',
      meta: 'Synthesized TTS',
      metaIcon: Icons.schedule,
      style: CoverStyle.article,
      duration: '4 min read',
      trailingIcon: Icons.play_circle,
      favorite: true,
    ),
    Book(
      title: 'Lịch sử Việt phục',
      author: 'Trần Quang Đức',
      badge: 'ePub',
      meta: '5 chapters',
      metaIcon: Icons.format_list_numbered,
      style: CoverStyle.epub,
      duration: '1h 45m',
      trailingIcon: Icons.headphones,
      favorite: true,
    ),
    Book(
      title: 'Tập Đọc & Ngữ Điệu',
      author: 'Giọng Nam Bộ',
      badge: 'TTS Draft',
      meta: '3 chapters',
      metaIcon: Icons.layers,
      style: CoverStyle.practice,
      centerTag: 'Practice',
    ),
  ];

  static const List<String> recentSearches = [
    'Truyện Kiều',
    'Lịch sử gốm sứ Bát Tràng',
    'Ngọc Huyền Nam Bộ',
    'Tin tức công nghệ',
    'Nguyễn Du',
  ];

  static const List<HistoryEntry> history = [
    HistoryEntry(
      excerpt: 'Triển lãm Việt phục cùng các hoạt động trải nghiệm nghề thủ '
          'công tại Bảo tàng TP.HCM thu hút đông đảo người trẻ...',
      timestamp: 'Nov 24, 2026 at 11:44 AM',
    ),
    HistoryEntry(
      excerpt: 'Lịch sử hình thành và phát triển của nghệ thuật gốm sứ truyền '
          'thống Việt Nam qua các thời kỳ...',
      timestamp: 'Nov 23, 2026 at 8:15 PM',
    ),
    HistoryEntry(
      excerpt: 'Những nét đặc sắc trong kiến trúc đình làng Bắc Bộ và giá trị '
          'văn hóa cộng đồng...',
      timestamp: 'Nov 21, 2026 at 3:30 PM',
    ),
    HistoryEntry(
      excerpt: 'Khám phá ẩm thực đường phố Hà Nội: Từ phở bò truyền thống đến '
          'bún chả...',
      timestamp: 'Nov 19, 2026 at 9:10 AM',
    ),
  ];
}
