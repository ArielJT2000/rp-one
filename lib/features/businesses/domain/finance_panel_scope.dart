/// Alcance del panel y filtros de cobro (Todos / Pepsi / Tortillería / Sigua).
enum FinancePanelScope {
  all,
  comidas,
  tortilleria,
  sigua;

  String get label {
    switch (this) {
      case FinancePanelScope.all:
        return 'Todos';
      case FinancePanelScope.comidas:
        return 'Pepsi';
      case FinancePanelScope.tortilleria:
        return 'Tortillería';
      case FinancePanelScope.sigua:
        return 'Sigua';
    }
  }

  bool matchesBusinessId(String businessId) {
    switch (this) {
      case FinancePanelScope.all:
        return true;
      case FinancePanelScope.comidas:
        return businessId == 'biz_comidas' || businessId == 'biz_pepsi';
      case FinancePanelScope.tortilleria:
        return businessId == 'biz_tortilleria';
      case FinancePanelScope.sigua:
        return businessId == 'biz_sigua';
    }
  }
}
