/// Pure-Dart CAD exceptions for geometry, persistence, and schema migration.
sealed class CadException implements Exception {
  final String message;
  const CadException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

class InvalidGeometryException extends CadException {
  const InvalidGeometryException(super.message);
}

class SchemaMigrationException extends CadException {
  const SchemaMigrationException(super.message);
}

class UnsupportedSchemaVersionException extends SchemaMigrationException {
  final int foundVersion;
  final int maxSupportedVersion;

  const UnsupportedSchemaVersionException(
    this.foundVersion,
    this.maxSupportedVersion,
  ) : super(
          'Unsupported project schema version: $foundVersion '
          '(max supported: $maxSupportedVersion)',
        );
}

class ProjectSerializationException extends CadException {
  const ProjectSerializationException(super.message);
}
