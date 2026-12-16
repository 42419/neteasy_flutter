import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/utils/feed_pic_urls.dart';
import 'package:neteasy_flutter/viewmodels/feed_event.dart';

/// 列表和大图页必须拿同一个低分辨率原比例预览地址，原图只在点「原图」时取。
void main() {
  const FeedPic pic = FeedPic(
    url: 'http://p3.music.126.net/square.jpg',
    originUrl: 'http://p4.music.126.net/origin.jpg',
  );

  test('预览：原图地址升 https + 1080x0 等比不裁', () {
    expect(
      FeedPicUrls.preview(pic),
      'https://p4.music.126.net/origin.jpg?imageView&thumbnail=1080x0',
    );
  });

  test('原图：原始地址升 https，不带缩放参数', () {
    expect(FeedPicUrls.origin(pic), 'https://p4.music.126.net/origin.jpg');
  });

  test('缺 originUrl 时退回列表地址；已有查询参数的不重复拼', () {
    const FeedPic onlyUrl = FeedPic(url: 'http://p3.music.126.net/a.jpg');
    expect(
      FeedPicUrls.preview(onlyUrl),
      'https://p3.music.126.net/a.jpg?imageView&thumbnail=1080x0',
    );
    const FeedPic withQuery = FeedPic(
      url: 'https://p3.music.126.net/a.jpg?param=100y100',
      originUrl: 'https://p3.music.126.net/a.jpg?imageView&thumbnail=200x0',
    );
    expect(
      FeedPicUrls.preview(withQuery),
      'https://p3.music.126.net/a.jpg?imageView&thumbnail=200x0',
    );
    expect(FeedPicUrls.preview(const FeedPic(url: '')), '');
  });
}
