/// Categorías frecuentes del Excel de Gastos (chips + libre).
enum ReceiptCategory {
  maseca,
  combustible,
  gas,
  horasExtras,
  bolsas,
  planilla,
  alquiler,
  reparacion,
  herramientas,
  materiaPrima,
  servicios,
  mantenimiento,
  otros;

  String get labelEs {
    switch (this) {
      case ReceiptCategory.maseca:
        return 'MASECA';
      case ReceiptCategory.combustible:
        return 'Combustible';
      case ReceiptCategory.gas:
        return 'Gas';
      case ReceiptCategory.horasExtras:
        return 'Horas extras';
      case ReceiptCategory.bolsas:
        return 'Bolsas';
      case ReceiptCategory.planilla:
        return 'Planilla';
      case ReceiptCategory.alquiler:
        return 'Alquiler';
      case ReceiptCategory.reparacion:
        return 'Reparación';
      case ReceiptCategory.herramientas:
        return 'Herramientas';
      case ReceiptCategory.materiaPrima:
        return 'Materia prima';
      case ReceiptCategory.servicios:
        return 'Servicios';
      case ReceiptCategory.mantenimiento:
        return 'Mantenimiento';
      case ReceiptCategory.otros:
        return 'Otros';
    }
  }

  String get excelCode => name;
}
