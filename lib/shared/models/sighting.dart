class Sighting {
  final String id, animalId, userId;
  final DateTime observedAt;
  final String? note;
  const Sighting({required this.id, required this.animalId, required this.userId,
      required this.observedAt, this.note});
}
