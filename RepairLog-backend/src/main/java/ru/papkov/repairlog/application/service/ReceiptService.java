package ru.papkov.repairlog.application.service;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import jakarta.persistence.EntityManager;
import ru.papkov.repairlog.application.dto.receipt.*;
import ru.papkov.repairlog.domain.exception.BusinessLogicException;
import ru.papkov.repairlog.domain.exception.EntityNotFoundException;
import ru.papkov.repairlog.domain.model.*;
import ru.papkov.repairlog.domain.repository.*;

import java.math.BigDecimal;
import java.util.List;

/**
 * Сервис управления чеками и платежами.
 * <p>
 * Возвращает entity — DTO-конверсия выполняется в контроллерах через маппер.
 * Для связанных коллекций (работы/платежи) используются специальные методы
 * {@link #getWorksByReceipt(Receipt)} и {@link #getPaymentsByReceipt(Receipt)}.
 * </p>
 *
 * @author aim-41tt
 */
@Service
public class ReceiptService {

    private final ReceiptRepository receiptRepository;
    private final RepairOrderRepository repairOrderRepository;
    private final RepairWorkRepository repairWorkRepository;
    private final RepairWorkItemRepository repairWorkItemRepository;
    private final ReceiptPaymentRepository receiptPaymentRepository;
    private final InventoryItemRepository inventoryItemRepository;
    private final InventoryMovementRepository inventoryMovementRepository;
    private final EmployeeRepository employeeRepository;
    private final TaxRateRepository taxRateRepository;
    private final DiscountTypeRepository discountTypeRepository;
    private final RepairStatusRepository repairStatusRepository;
    private final StatusHistoryRepository statusHistoryRepository;
    private final EntityManager entityManager;

    public ReceiptService(ReceiptRepository receiptRepository, RepairOrderRepository repairOrderRepository,
            RepairWorkRepository repairWorkRepository, RepairWorkItemRepository repairWorkItemRepository,
            ReceiptPaymentRepository receiptPaymentRepository, InventoryItemRepository inventoryItemRepository,
            InventoryMovementRepository inventoryMovementRepository, EmployeeRepository employeeRepository,
            TaxRateRepository taxRateRepository, DiscountTypeRepository discountTypeRepository,
            RepairStatusRepository repairStatusRepository, StatusHistoryRepository statusHistoryRepository,
            EntityManager entityManager) {
        this.receiptRepository = receiptRepository;
        this.repairOrderRepository = repairOrderRepository;
        this.repairWorkRepository = repairWorkRepository;
        this.repairWorkItemRepository = repairWorkItemRepository;
        this.receiptPaymentRepository = receiptPaymentRepository;
        this.inventoryItemRepository = inventoryItemRepository;
        this.inventoryMovementRepository = inventoryMovementRepository;
        this.employeeRepository = employeeRepository;
        this.taxRateRepository = taxRateRepository;
        this.discountTypeRepository = discountTypeRepository;
        this.repairStatusRepository = repairStatusRepository;
        this.statusHistoryRepository = statusHistoryRepository;
        this.entityManager = entityManager;
    }

	/**
	 * Установить налоговую ставку и/или тип скидки для чека (RECEPTIONIST).
	 * <p>
	 * Оба параметра опциональны: {@code null} снимает соответствующее значение.
	 * После сохранения вызывается PL/pgSQL-функция {@code recalc_receipt_total},
	 * т.к. изменение только FK-полей не срабатывает по существующим триггерам.
	 * </p>
	 *
	 * @return обновлённый чек с пересчитанными суммами
	 */
	@Transactional
	public Receipt updateFinancials(Long receiptId, Long taxRateId, Long discountTypeId) {
		Receipt receipt = receiptRepository.findById(receiptId)
				.orElseThrow(() -> new EntityNotFoundException("Чек не найден"));

		if (!receipt.isEditable()) {
			throw new BusinessLogicException("Чек заблокирован для редактирования");
		}

		// Налог: null → снять, иначе — проверить существование
		if (taxRateId == null) {
			receipt.setTaxRate(null);
		} else {
			TaxRate taxRate = taxRateRepository.findById(taxRateId)
					.orElseThrow(() -> new EntityNotFoundException("Налоговая ставка не найдена"));
			receipt.setTaxRate(taxRate);
		}

		// Скидка: null → снять, иначе — проверить существование
		if (discountTypeId == null) {
			receipt.setDiscountType(null);
		} else {
			DiscountType discountType = discountTypeRepository.findById(discountTypeId)
					.orElseThrow(() -> new EntityNotFoundException("Тип скидки не найден"));
			receipt.setDiscountType(discountType);
		}

        receiptRepository.save(receipt);

        // Явный вызов PL/pgSQL-функции пересчёта: FK-поля tax_rate_id / discount_type_id
        // не покрываются триггерами на repair_works / repair_work_items.
        entityManager.createNativeQuery("SELECT recalc_receipt_total(:id)")
                .setParameter("id", receiptId)
                .getSingleResult();

        // Перечитать с JOIN FETCH — один запрос загружает Receipt + repairOrder + taxRate + discountType.
        // Предотвращает LazyInitializationException при spring.jpa.open-in-view=false.
        return receiptRepository.findByIdWithFinancials(receiptId)
                .orElseThrow(() -> new EntityNotFoundException("Чек не найден после обновления"));
	}

	/**
	 * Получить чек по заказу на ремонт.
	 */
	@Transactional(readOnly = true)
	public Receipt getByOrderId(Long orderId) {
		RepairOrder order = repairOrderRepository.findById(orderId)
				.orElseThrow(() -> new EntityNotFoundException("Заказ не найден"));
		return receiptRepository.findByRepairOrder(order)
				.orElseThrow(() -> new EntityNotFoundException("Чек не найден для заказа: " + orderId));
	}

	/**
	 * Получить работы, относящиеся к чеку.
	 */
	@Transactional(readOnly = true)
	public List<RepairWork> getWorksByReceipt(Receipt receipt) {
		return repairWorkRepository.findByReceipt(receipt);
	}

	/**
	 * Получить платежи, относящиеся к чеку.
	 */
	@Transactional(readOnly = true)
	public List<ReceiptPayment> getPaymentsByReceipt(Receipt receipt) {
		return receiptPaymentRepository.findByReceipt(receipt);
	}

	/**
	 * Добавить работу к чеку (TECHNICIAN).
	 */
	@Transactional
	public void addWork(AddRepairWorkRequest request, String employeeLogin) {
		Receipt receipt = receiptRepository.findById(request.getReceiptId())
				.orElseThrow(() -> new EntityNotFoundException("Чек не найден"));

		RepairOrder order = receipt.getRepairOrder();
		if (order.getAssignedMaster() == null || !order.getAssignedMaster().getLogin().equals(employeeLogin)) {
			throw new BusinessLogicException("Вы не являетесь мастером этого заказа");
		}

		if (!receipt.isEditable()) {
			throw new BusinessLogicException("Чек заблокирован для редактирования");
		}

		Employee employee = employeeRepository.findByLogin(employeeLogin)
				.orElseThrow(() -> new EntityNotFoundException("Сотрудник не найден"));

		RepairWork work = new RepairWork();
		work.setReceipt(receipt);
		work.setEmployee(employee);
		work.setDescription(request.getDescription());
		work.setPrice(request.getPrice());
		repairWorkRepository.save(work);
	}

	/**
	 * Обновить работу (TECHNICIAN).
	 */
	@Transactional
	public void updateWork(Long workId, UpdateWorkRequest request, String employeeLogin) {
		RepairWork work = repairWorkRepository.findById(workId)
				.orElseThrow(() -> new EntityNotFoundException("Работа не найдена"));

		Receipt receipt = work.getReceipt();
		RepairOrder order = receipt.getRepairOrder();

		// Проверка: мастер этого заказа
		if (order.getAssignedMaster() == null || !order.getAssignedMaster().getLogin().equals(employeeLogin)) {
			throw new BusinessLogicException("Вы не являетесь мастером этого заказа");
		}

		if (!receipt.isEditable()) {
			throw new BusinessLogicException("Чек заблокирован для редактирования");
		}

		work.setDescription(request.getDescription());
		work.setPrice(request.getPrice());
		repairWorkRepository.save(work);
	}

	/**
	 * Добавить запчасть в чек (с привязкой к работе или напрямую). Автоматически
	 * списывает со склада.
	 */
	@Transactional
	public void addPart(Long receiptId, AddPartRequest request, String employeeLogin) {
		Receipt receipt = receiptRepository.findById(receiptId)
				.orElseThrow(() -> new EntityNotFoundException("Чек не найден"));

		RepairOrder order = receipt.getRepairOrder();
		if (order.getAssignedMaster() == null || !order.getAssignedMaster().getLogin().equals(employeeLogin)) {
			throw new BusinessLogicException("Вы не являетесь мастером этого заказа");
		}

		if (!receipt.isEditable()) {
			throw new BusinessLogicException("Чек заблокирован для редактирования");
		}

		InventoryItem item = inventoryItemRepository.findById(request.getInventoryItemId())
				.orElseThrow(() -> new EntityNotFoundException("Складская позиция не найдена"));

		// Проверка остатков
		if (item.getQuantity() < request.getQuantity()) {
			throw new BusinessLogicException("Недостаточно товара на складе. Доступно: " + item.getQuantity());
		}

		Employee employee = employeeRepository.findByLogin(employeeLogin)
				.orElseThrow(() -> new EntityNotFoundException("Сотрудник не найден"));

		// Списываем со склада
		item.decreaseQuantity(request.getQuantity());
		inventoryItemRepository.save(item);

		// Записываем движение
		InventoryMovement movement = new InventoryMovement(item, InventoryMovement.MovementType.РАСХОД,
				request.getQuantity(), order, null, employee, "Списание для заказа " + order.getOrderNumber());
		inventoryMovementRepository.save(movement);

		// Создаём запись в repair_work_items
		RepairWorkItem workItem = new RepairWorkItem();
		workItem.setInventoryItem(item);
		workItem.setQuantity(request.getQuantity());
		workItem.setPrice(request.getPrice());

		if (request.getWorkId() != null) {
			// Привязка к работе
			RepairWork work = repairWorkRepository.findById(request.getWorkId())
					.orElseThrow(() -> new EntityNotFoundException("Работа не найдена"));
			if (!work.getReceipt().getId().equals(receiptId)) {
				throw new BusinessLogicException("Работа не принадлежит этому чеку");
			}
			workItem.setRepairWork(work);
		} else {
			// Прямая привязка к чеку
			workItem.setReceipt(receipt);
		}

		repairWorkItemRepository.save(workItem);
	}

	/**
	 * Получить запчасти, привязанные напрямую к чеку (без работы).
	 */
	@Transactional(readOnly = true)
	public List<RepairWorkItem> getPartsByReceipt(Receipt receipt) {
		return repairWorkItemRepository.findByReceipt(receipt);
	}

	/**
	 * Получить запчасти, привязанные к работе.
	 */
	@Transactional(readOnly = true)
	public List<RepairWorkItem> getPartsByWork(RepairWork work) {
		return repairWorkItemRepository.findByRepairWork(work);
	}

	/**
	 * Провести оплату (RECEPTIONIST). Используется PESSIMISTIC_WRITE для
	 * предотвращения race condition при параллельных платежах.
	 *
	 * <p>
	 * Проверки перед проведением платежа:
	 * </p>
	 * <ul>
	 * <li>B-03: заказ должен иметь финальный или готовый статус (READY /
	 * ISSUED).</li>
	 * <li>B-04: transactionId уникален для данного чека — предотвращает дубли.</li>
	 * </ul>
	 */
	@Transactional
	public void processPayment(CreatePaymentRequest request, String acceptedByLogin) {
		Receipt receipt = receiptRepository.findByIdForUpdate(request.getReceiptId())
				.orElseThrow(() -> new EntityNotFoundException("Чек не найден"));

		// B-03: разрешаем оплату только когда заказ готов к выдаче или уже выдан
		String statusCode = receipt.getRepairOrder().getCurrentStatus().getCode();
		if (!java.util.Set.of(RepairOrderStatusCode.READY, RepairOrderStatusCode.ISSUED).contains(statusCode)) {
			throw new IllegalStateException(
					"Оплата доступна только для заказов в статусе «Готов к выдаче» или «Выдан». " + "Текущий статус: "
							+ receipt.getRepairOrder().getCurrentStatus().getName());
		}

		// B-04: идемпотентность — отклоняем повторный transactionId
		String transactionId = request.getTransactionId();
		if (transactionId != null && !transactionId.isBlank()
				&& receiptPaymentRepository.existsByReceiptAndTransactionId(receipt, transactionId)) {
			throw new IllegalStateException("Платёж с таким идентификатором транзакции уже проведён");
		}

		Employee acceptedBy = employeeRepository.findByLogin(acceptedByLogin)
				.orElseThrow(() -> new EntityNotFoundException("Сотрудник не найден"));

		// блокируем чек при первом платеже
		if (!receipt.getLocked()) {
			receipt.lock(acceptedBy);
			receiptRepository.save(receipt);
		}

        ReceiptPayment payment = new ReceiptPayment();
        payment.setReceipt(receipt);
        payment.setPaidAmount(request.getPaidAmount());
        payment.setPaymentMethod(ReceiptPayment.PaymentMethod.valueOf(request.getPaymentMethod()));
        payment.setAcceptedBy(acceptedBy);
        payment.setTransactionId(transactionId);
        receiptPaymentRepository.save(payment);
        // обновление payment_status идёт через триггер в БД

        // Автоматическая смена статуса на "Выдан" при полной оплате
        BigDecimal totalPaid = receiptPaymentRepository.getTotalPaidAmount(receipt);
        if (totalPaid.compareTo(receipt.getTotalAmount()) >= 0) {
            RepairOrder order = receipt.getRepairOrder();
            // Меняем статус только если ещё не ISSUED
            if (!RepairOrderStatusCode.ISSUED.equals(order.getCurrentStatus().getCode())) {
                RepairStatus issuedStatus = repairStatusRepository.findByCode(RepairOrderStatusCode.ISSUED)
                        .orElseThrow(() -> new EntityNotFoundException("Статус 'ISSUED' не найден"));
                order.setCurrentStatus(issuedStatus);
                order.complete(); // Устанавливаем actual_completion_date
                repairOrderRepository.save(order);

                // Записываем в историю статусов
                StatusHistory history = new StatusHistory();
                history.setRepairOrder(order);
                history.setStatus(issuedStatus);
                history.setChangedBy(acceptedBy);
                history.setComment("Автоматическая смена статуса после полной оплаты");
                statusHistoryRepository.save(history);
            }
        }
    }
}
