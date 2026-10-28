/// Área operativa del gasto (columna del Excel de Tortillería).
enum ExpenseArea {
  produccion,
  administracion,
  mantenimiento,
  gerencia;

  String get labelEs {
    switch (this) {
      case ExpenseArea.produccion:
        return 'Producción';
      case ExpenseArea.administracion:
        return 'Administración';
      case ExpenseArea.mantenimiento:
        return 'Mantenimiento';
      case ExpenseArea.gerencia:
        return 'Gerencia';
    }
  }
}

/// Forma de pago usada en el Excel / panel «Crédito».
enum PaymentMethod {
  efectivo,
  transferencia,
  porPagar;

  String get labelEs {
    switch (this) {
      case PaymentMethod.efectivo:
        return 'Efectivo';
      case PaymentMethod.transferencia:
        return 'Transferencia';
      case PaymentMethod.porPagar:
        return 'Crédito';
    }
  }

  bool get countsAsPayable => this == PaymentMethod.porPagar;
}
