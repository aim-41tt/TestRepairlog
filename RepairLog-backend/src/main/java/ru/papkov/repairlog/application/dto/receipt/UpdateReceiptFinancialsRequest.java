package ru.papkov.repairlog.application.dto.receipt;

/**
 * Запрос на установку/изменение налоговой ставки и типа скидки чека. Оба поля
 * опциональны:
 * <ul>
 * <li>{@code taxRateId == null} — снять налог (будет пересчитано как 0%);</li>
 * <li>{@code discountTypeId == null} — снять скидку.</li>
 * </ul>
 * Чтобы оставить текущее значение, клиент должен передать существующий ID.
 *
 * @author aim-41tt
 */
public class UpdateReceiptFinancialsRequest {

	/**
	 * ID налоговой ставки из справочника {@code tax_rates}. {@code null} — снять
	 * налог.
	 */
	private Long taxRateId;

	/**
	 * ID типа скидки из справочника {@code discount_types}. {@code null} — снять
	 * скидку.
	 */
	private Long discountTypeId;

	public UpdateReceiptFinancialsRequest() {
	}

	public Long getTaxRateId() {
		return taxRateId;
	}

	public void setTaxRateId(Long taxRateId) {
		this.taxRateId = taxRateId;
	}

	public Long getDiscountTypeId() {
		return discountTypeId;
	}

	public void setDiscountTypeId(Long discountTypeId) {
		this.discountTypeId = discountTypeId;
	}
}