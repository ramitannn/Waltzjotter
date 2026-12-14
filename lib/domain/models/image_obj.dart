part of 'canvas_object.dart';

/// A picture on the page. The pixels live in storage under [imageId]
/// (step 6), so pages stay small and one image can appear more than once.
final class ImageObj extends BoxedObject {
  ImageObj({required super.box, required this.imageId});

  final String imageId;

  @override
  ImageObj transformed(Similarity t) =>
      ImageObj(box: box.transformed(t), imageId: imageId);

  @override
  ImageObj withBox(Box box) => ImageObj(box: box, imageId: imageId);
}
