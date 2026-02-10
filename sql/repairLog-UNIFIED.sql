-- ════════════════════════════════════════════════════════════════════════════
-- CRM RepairLog - ПОЛНАЯ СХЕМА БАЗЫ ДАННЫХ
-- Версия: 2.1 UNIFIED (с поддержкой запчастей в чеке с работой или без)
-- Дата: 25 мая 2026
-- ════════════════════════════════════════════════════════════════════════════

-- РАСШИРЕНИЯ
CREATE EXTENSION IF NOT EXISTS citext;

-- Sequence для генерации уникальных номеров заявок на поставку (атомарная операция)
CREATE SEQUENCE IF NOT EXISTS supply_request_number_seq
    START 1 INCREMENT 1 NO CYCLE;

CREATE SEQUENCE IF NOT EXISTS order_number_seq;

-- ════════════════════════════════════════════════════════════════════════════
-- РОЛИ И СОТРУДНИКИ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE roles (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);

COMMENT ON TABLE roles IS 'Роли пользователей системы (ADMIN, TECHNICIAN, RECEPTIONIST)';

CREATE TABLE employees (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    surname VARCHAR(100) NOT NULL,
    patronymic VARCHAR(100),
    date_birth DATE NOT NULL,
    login CITEXT NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    blocked BOOLEAN NOT NULL DEFAULT FALSE,
    
    last_password_change TIMESTAMP NOT NULL DEFAULT NOW(),
    failed_login_attempts INTEGER NOT NULL DEFAULT 0,
    last_login TIMESTAMP,
    account_locked_until TIMESTAMP,
    
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP
);

COMMENT ON TABLE employees IS 'Сотрудники системы';
COMMENT ON COLUMN employees.last_password_change IS 'Дата последней смены пароля для отслеживания политики паролей';
COMMENT ON COLUMN employees.failed_login_attempts IS 'Счетчик неудачных попыток входа для защиты от brute-force атак';
COMMENT ON COLUMN employees.last_login IS 'Время последнего успешного входа в систему';
COMMENT ON COLUMN employees.account_locked_until IS 'Время до которого аккаунт заблокирован после превышения попыток входа';

CREATE TABLE employee_roles (
    employee_id BIGINT NOT NULL,
    role_id BIGINT NOT NULL,
    PRIMARY KEY (employee_id, role_id),
    FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE,
    FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE CASCADE
);

COMMENT ON TABLE employee_roles IS 'Связь сотрудников с их ролями (many-to-many)';

-- ════════════════════════════════════════════════════════════════════════════
-- ЖУРНАЛ АУДИТА БЕЗОПАСНОСТИ (152-ФЗ)
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE security_audit_log (
    id BIGSERIAL PRIMARY KEY,
    event_type VARCHAR(50) NOT NULL,
    employee_id BIGINT,
    ip_address VARCHAR(50),
    user_agent TEXT,
    resource_type VARCHAR(50),
    resource_id BIGINT,
    action VARCHAR(50),
    result VARCHAR(20) NOT NULL,
    details JSONB,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    
    FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE SET NULL,
    
    CHECK (event_type IN ('LOGIN', 'LOGOUT', 'LOGIN_FAILED', 'ACCESS_DENIED', 'DATA_ACCESS', 
                          'DATA_CREATE', 'DATA_UPDATE', 'DATA_DELETE', 'PASSWORD_CHANGE', 
                          'SESSION_TERMINATED')),
    CHECK (result IN ('SUCCESS', 'FAILURE', 'DENIED'))
);

COMMENT ON TABLE security_audit_log IS 'Журнал аудита действий с персональными данными (требование 152-ФЗ)';

-- ════════════════════════════════════════════════════════════════════════════
-- КЛИЕНТЫ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE clients (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    surname VARCHAR(100) NOT NULL,
    patronymic VARCHAR(100),
    date_birth DATE,
    phone VARCHAR(20) NOT NULL UNIQUE
        CHECK (phone ~ '^[0-9+() -]{6,20}$'),
    email VARCHAR(100)
        CHECK (email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
    
    consent_given BOOLEAN NOT NULL DEFAULT FALSE,
    consent_date TIMESTAMP,
    data_retention_until DATE,
    notifications_enabled BOOLEAN NOT NULL DEFAULT FALSE,

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP
);

COMMENT ON TABLE clients IS 'Клиенты сервисного центра';

-- ════════════════════════════════════════════════════════════════════════════
-- УСТРОЙСТВА
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE device_types (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE brands (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE models (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    brand_id BIGINT NOT NULL,
    UNIQUE (name, brand_id),
    FOREIGN KEY (brand_id) REFERENCES brands(id)
);

CREATE TABLE devices (
    id BIGSERIAL PRIMARY KEY,
    device_type_id BIGINT NOT NULL,
    model_id BIGINT NOT NULL,
    client_id BIGINT,
    serial_number VARCHAR(100) UNIQUE,
    is_client_owned BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (device_type_id) REFERENCES device_types(id),
    FOREIGN KEY (model_id) REFERENCES models(id),
    FOREIGN KEY (client_id) REFERENCES clients(id),
    
    CONSTRAINT chk_client_owned CHECK (
        (is_client_owned = TRUE AND client_id IS NOT NULL)
        OR
        (is_client_owned = FALSE)
    )
);

COMMENT ON TABLE devices IS 'Устройства, принятые в ремонт';

-- ════════════════════════════════════════════════════════════════════════════
-- СТАТУСЫ И ПРИОРИТЕТЫ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE repair_statuses (
    id BIGSERIAL PRIMARY KEY,
    name    VARCHAR(50) NOT NULL UNIQUE,
    code    VARCHAR(30) NOT NULL UNIQUE,
    is_final BOOLEAN    NOT NULL DEFAULT FALSE
);

CREATE TABLE supply_request_statuses (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE repair_priorities (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    sort_order INTEGER NOT NULL UNIQUE,
    color_hex VARCHAR(7),
    description TEXT
);

-- ════════════════════════════════════════════════════════════════════════════
-- ЗАЯВКИ НА РЕМОНТ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE repair_orders (
    id BIGSERIAL PRIMARY KEY,
    order_number VARCHAR(50) UNIQUE,
    client_id BIGINT NOT NULL,
    device_id BIGINT NOT NULL,
    accepted_by_id BIGINT NOT NULL,
    assigned_master_id BIGINT,
    current_status_id BIGINT NOT NULL,
    priority_id BIGINT,
    
    client_complaint TEXT,
    external_condition TEXT,
    warranty_repair BOOLEAN NOT NULL DEFAULT FALSE,
    estimated_completion_date DATE,
    actual_completion_date TIMESTAMP,
    
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (client_id) REFERENCES clients(id),
    FOREIGN KEY (device_id) REFERENCES devices(id),
    FOREIGN KEY (accepted_by_id) REFERENCES employees(id),
    FOREIGN KEY (assigned_master_id) REFERENCES employees(id),
    FOREIGN KEY (current_status_id) REFERENCES repair_statuses(id),
    FOREIGN KEY (priority_id) REFERENCES repair_priorities(id)
);

CREATE TABLE status_history (
    id BIGSERIAL PRIMARY KEY,
    repair_order_id BIGINT NOT NULL,
    status_id BIGINT NOT NULL,
    changed_at TIMESTAMP NOT NULL DEFAULT NOW(),
    changed_by BIGINT NOT NULL,
    comment TEXT,

    FOREIGN KEY (repair_order_id) REFERENCES repair_orders(id) ON DELETE CASCADE,
    FOREIGN KEY (status_id) REFERENCES repair_statuses(id),
    FOREIGN KEY (changed_by) REFERENCES employees(id)
);

-- ════════════════════════════════════════════════════════════════════════════
-- ДИАГНОСТИКА И МЕСТОПОЛОЖЕНИЕ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE diagnostics (
    id BIGSERIAL PRIMARY KEY,
    repair_order_id BIGINT NOT NULL UNIQUE,
    description TEXT NOT NULL,
    solution TEXT,
    performed_by BIGINT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (repair_order_id) REFERENCES repair_orders(id) ON DELETE CASCADE,
    FOREIGN KEY (performed_by) REFERENCES employees(id)
);

CREATE TABLE device_locations (
    id BIGSERIAL PRIMARY KEY,
    device_id BIGINT NOT NULL,
    location VARCHAR(100) NOT NULL,
    moved_at TIMESTAMP NOT NULL DEFAULT NOW(),
    moved_by BIGINT NOT NULL,
    comment TEXT,

    FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE,
    FOREIGN KEY (moved_by) REFERENCES employees(id)
);

-- ════════════════════════════════════════════════════════════════════════════
-- НАЛОГИ, СКИДКИ И ЧЕКИ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE tax_rates (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    percent NUMERIC(5,2) NOT NULL CHECK (percent >= 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP
);

CREATE TABLE discount_types (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    percent NUMERIC(5,2) CHECK (percent >= 0 AND percent <= 100),
    fixed_amount NUMERIC(12,2) CHECK (fixed_amount >= 0),
    
    CONSTRAINT chk_discount_type CHECK (
        (percent IS NOT NULL AND fixed_amount IS NULL)
        OR
        (percent IS NULL AND fixed_amount IS NOT NULL)
    )
);

CREATE TABLE receipts (
    id BIGSERIAL PRIMARY KEY,
    repair_order_id BIGINT NOT NULL UNIQUE,

    subtotal NUMERIC(12,2) NOT NULL DEFAULT 0,
    discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
    tax_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
    total_amount NUMERIC(12,2) NOT NULL DEFAULT 0,

    tax_rate_id BIGINT,
    discount_type_id BIGINT,
    
    payment_status VARCHAR(20) NOT NULL DEFAULT 'UNPAID',
    locked BOOLEAN NOT NULL DEFAULT FALSE,
    locked_at TIMESTAMP,
    locked_by BIGINT,

    version BIGINT NOT NULL DEFAULT 0,

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (repair_order_id) REFERENCES repair_orders(id) ON DELETE CASCADE,
    FOREIGN KEY (tax_rate_id) REFERENCES tax_rates(id),
    FOREIGN KEY (discount_type_id) REFERENCES discount_types(id),
    FOREIGN KEY (locked_by) REFERENCES employees(id),
    
    CONSTRAINT chk_payment_status CHECK (payment_status IN ('UNPAID', 'PARTIALLY_PAID', 'FULLY_PAID', 'REFUNDED'))
);

CREATE TABLE repair_works (
    id BIGSERIAL PRIMARY KEY,
    receipt_id BIGINT NOT NULL,
    employee_id BIGINT NOT NULL,
    description TEXT NOT NULL,
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,
    completed_at TIMESTAMP NOT NULL DEFAULT NOW(),

    FOREIGN KEY (receipt_id) REFERENCES receipts(id) ON DELETE CASCADE,
    FOREIGN KEY (employee_id) REFERENCES employees(id)
);

-- ════════════════════════════════════════════════════════════════════════════
-- СКЛАД И ИЗНОС
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE degree_wears (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    wear_percent INTEGER CHECK (wear_percent BETWEEN 0 AND 100)
);

CREATE TABLE inventory_items (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(150) NOT NULL,
    serial_number VARCHAR(100) UNIQUE,
    degree_wear_id BIGINT NOT NULL,
    is_device BOOLEAN NOT NULL,
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity >= 0),
    in_stock BOOLEAN NOT NULL DEFAULT TRUE,
    min_stock_level INTEGER DEFAULT 0,

    preferred_supplier_id BIGINT,
    last_purchase_price NUMERIC(12,2),
    current_market_price NUMERIC(12,2),
    price_updated_at TIMESTAMP,
    reorder_quantity INTEGER DEFAULT 0,
    pack_size INTEGER NOT NULL DEFAULT 1,

    version BIGINT NOT NULL DEFAULT 0,

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (degree_wear_id) REFERENCES degree_wears(id),

    CONSTRAINT chk_serial_quantity CHECK (
        (serial_number IS NULL AND quantity >= 0)
        OR
        (serial_number IS NOT NULL AND quantity = 1)
    )
);

CREATE TABLE inventory_movements (
    id BIGSERIAL PRIMARY KEY,
    inventory_item_id BIGINT NOT NULL,
    movement_type VARCHAR(50) NOT NULL,
    quantity INTEGER NOT NULL,
    related_repair_order_id BIGINT,
    related_supply_request_id BIGINT,
    performed_by BIGINT NOT NULL,
    comment TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (inventory_item_id) REFERENCES inventory_items(id) ON DELETE CASCADE,
    FOREIGN KEY (related_repair_order_id) REFERENCES repair_orders(id),
    FOREIGN KEY (performed_by) REFERENCES employees(id),
    
    CHECK (movement_type IN ('ПРИХОД', 'РАСХОД', 'РЕЗЕРВ', 'СПИСАНИЕ', 'ВОЗВРАТ', 'КОРРЕКТИРОВКА'))
);

-- ════════════════════════════════════════════════════════════════════════════
-- ЗАПЧАСТИ В РАБОТАХ И В ЧЕКЕ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE repair_work_items (
    id BIGSERIAL PRIMARY KEY,
    repair_work_id BIGINT,
    receipt_id BIGINT,
    inventory_item_id BIGINT NOT NULL,
    quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),

    FOREIGN KEY (repair_work_id) REFERENCES repair_works(id) ON DELETE CASCADE,
    FOREIGN KEY (receipt_id) REFERENCES receipts(id) ON DELETE CASCADE,
    FOREIGN KEY (inventory_item_id) REFERENCES inventory_items(id),

    CONSTRAINT chk_work_or_receipt CHECK (
        (repair_work_id IS NOT NULL AND receipt_id IS NULL)
        OR
        (repair_work_id IS NULL AND receipt_id IS NOT NULL)
    )
);

-- ════════════════════════════════════════════════════════════════════════════
-- ОПЛАТЫ КЛИЕНТОВ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE receipt_payments (
    id BIGSERIAL PRIMARY KEY,
    receipt_id BIGINT NOT NULL,
    paid_amount NUMERIC(12,2) NOT NULL CHECK (paid_amount > 0),
    payment_method VARCHAR(8) NOT NULL,
    transaction_id VARCHAR(100),
    payment_details JSONB,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,
    paid_at TIMESTAMP NOT NULL DEFAULT NOW(),
    accepted_by BIGINT NOT NULL,

    FOREIGN KEY (receipt_id) REFERENCES receipts(id) ON DELETE CASCADE,
    FOREIGN KEY (accepted_by) REFERENCES employees(id),
    
    CHECK (payment_method IN ('CASH', 'CARD', 'TRANSFER', 'OTHER'))
);

-- ════════════════════════════════════════════════════════════════════════════
-- ПОСТАВЩИКИ И ДОГОВОРЫ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE suppliers (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(200) NOT NULL UNIQUE,
    phone VARCHAR(50) CHECK (phone IS NULL OR phone ~ '^[0-9+() -]{6,20}$'),
    email VARCHAR(100) CHECK (email IS NULL OR email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
    contact_person VARCHAR(100),
    address TEXT,
    inn VARCHAR(12),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    integration_type VARCHAR(20) NOT NULL DEFAULT 'MANUAL',
    price_source VARCHAR(20) NOT NULL DEFAULT 'MANUAL',
    order_method VARCHAR(20) NOT NULL DEFAULT 'PHONE',
    website_url VARCHAR(500),
    contact_messenger VARCHAR(200),
    price_list_email VARCHAR(100),
    external_supplier_id VARCHAR(100),

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    CHECK (integration_type IN ('FULL_AUTO', 'PRICE_ONLY', 'MANUAL')),
    CHECK (price_source IN ('API', 'WEBSITE', 'EMAIL', 'MANUAL')),
    CHECK (order_method IN ('API', 'WEBSITE', 'EMAIL', 'MESSENGER', 'PHONE'))
);

-- Добавляем FK от inventory_items к suppliers (таблица suppliers создана после inventory_items)
ALTER TABLE inventory_items
    ADD CONSTRAINT fk_inventory_preferred_supplier
    FOREIGN KEY (preferred_supplier_id) REFERENCES suppliers(id) ON DELETE SET NULL;

CREATE TABLE supplier_contracts (
    id BIGSERIAL PRIMARY KEY,
    supplier_id BIGINT NOT NULL,
    contract_number VARCHAR(100) NOT NULL UNIQUE,
    signed_at DATE NOT NULL,
    valid_until DATE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    FOREIGN KEY (supplier_id) REFERENCES suppliers(id)
);

-- ════════════════════════════════════════════════════════════════════════════
-- ЗАПРОСЫ НА ПОСТАВКУ И СЧЕТА
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE supply_requests (
    id BIGSERIAL PRIMARY KEY,
    request_number VARCHAR(30) UNIQUE,
    supplier_id BIGINT,
    contract_id BIGINT,
    requested_by BIGINT NOT NULL,
    approved_by BIGINT,
    related_repair_order BIGINT,
    status_id BIGINT NOT NULL,
    total_amount NUMERIC(12,2),
    comment TEXT,
    expected_delivery_date TIMESTAMP,

    source VARCHAR(20) NOT NULL DEFAULT 'MANUAL',
    external_order_id VARCHAR(100),
    external_order_status VARCHAR(50),

    version BIGINT NOT NULL DEFAULT 0,

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (supplier_id) REFERENCES suppliers(id),
    FOREIGN KEY (contract_id) REFERENCES supplier_contracts(id),
    FOREIGN KEY (requested_by) REFERENCES employees(id),
    FOREIGN KEY (approved_by) REFERENCES employees(id),
    FOREIGN KEY (related_repair_order) REFERENCES repair_orders(id),
    FOREIGN KEY (status_id) REFERENCES supply_request_statuses(id),

    CHECK (source IN ('MANUAL', 'TECHNICIAN', 'AUTO_REORDER'))
);

CREATE TABLE supply_request_items (
    id BIGSERIAL PRIMARY KEY,
    supply_request_id BIGINT NOT NULL,
    inventory_item_id BIGINT,
    item_name VARCHAR(200) NOT NULL,
    part_number VARCHAR(100),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12,2),
    total_price NUMERIC(12,2),

    FOREIGN KEY (supply_request_id) REFERENCES supply_requests(id) ON DELETE CASCADE,
    FOREIGN KEY (inventory_item_id) REFERENCES inventory_items(id)
);

CREATE TABLE supplier_invoices (
    id BIGSERIAL PRIMARY KEY,
    supply_request_id BIGINT NOT NULL,
    supplier_id BIGINT NOT NULL,
    invoice_number VARCHAR(50) NOT NULL,
    invoice_date DATE NOT NULL,
    total_amount NUMERIC(12,2) NOT NULL,
    due_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING',

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (supply_request_id) REFERENCES supply_requests(id),
    FOREIGN KEY (supplier_id) REFERENCES suppliers(id),

    CHECK (status IN ('PENDING', 'PAID', 'OVERDUE', 'CANCELLED'))
);

CREATE TABLE supplier_payments (
    id BIGSERIAL PRIMARY KEY,
    supply_request_id BIGINT NOT NULL,
    paid_amount NUMERIC(12,2) NOT NULL,
    payment_method VARCHAR(20) NOT NULL,
    paid_at TIMESTAMP NOT NULL DEFAULT NOW(),
    paid_by BIGINT NOT NULL,
    transaction_id VARCHAR(100),
    comment TEXT,

    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (supply_request_id) REFERENCES supply_requests(id),
    FOREIGN KEY (paid_by) REFERENCES employees(id),

    CHECK (payment_method IN ('CASH', 'CARD', 'TRANSFER', 'OTHER'))
);

-- ════════════════════════════════════════════════════════════════════════════
-- НАСТРОЙКИ И УВЕДОМЛЕНИЯ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TABLE supply_settings (
    id BIGSERIAL PRIMARY KEY,
    setting_key VARCHAR(100) NOT NULL UNIQUE,
    setting_value VARCHAR(500) NOT NULL,
    description TEXT,
    last_modified_at TIMESTAMP,
    modified_by BIGINT,

    FOREIGN KEY (modified_by) REFERENCES employees(id)
);

CREATE TABLE notification_templates (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    trigger_event VARCHAR(50) NOT NULL,
    sms_template TEXT,
    email_subject VARCHAR(200),
    email_template TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE notifications (
    id BIGSERIAL PRIMARY KEY,
    client_id BIGINT NOT NULL,
    repair_order_id BIGINT,
    notification_type VARCHAR(20) NOT NULL,
    message TEXT NOT NULL,
    sent_at TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    error_message TEXT,
    retry_count INTEGER NOT NULL DEFAULT 0,
    last_attempt TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_modified_at TIMESTAMP,

    FOREIGN KEY (client_id) REFERENCES clients(id),
    FOREIGN KEY (repair_order_id) REFERENCES repair_orders(id),
    
    CHECK (notification_type IN ('SMS', 'EMAIL', 'PUSH')),
    CHECK (status IN ('PENDING', 'SENT', 'FAILED', 'CANCELLED'))
);

-- ════════════════════════════════════════════════════════════════════════════
-- ФУНКЦИИ (FUNCTIONS)
-- ════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION recalc_receipt_total(p_receipt_id BIGINT)
RETURNS VOID AS $$
DECLARE
    v_work NUMERIC(12,2);
    v_parts_via_work NUMERIC(12,2);
    v_parts_direct NUMERIC(12,2);
    v_subtotal NUMERIC(12,2);
    v_tax_percent NUMERIC(5,2);
    v_discount NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(price), 0) INTO v_work FROM repair_works WHERE receipt_id = p_receipt_id;
    SELECT COALESCE(SUM(rwi.price * rwi.quantity), 0) INTO v_parts_via_work 
    FROM repair_work_items rwi JOIN repair_works rw ON rw.id = rwi.repair_work_id WHERE rw.receipt_id = p_receipt_id;
    SELECT COALESCE(SUM(price * quantity), 0) INTO v_parts_direct FROM repair_work_items WHERE receipt_id = p_receipt_id;

    v_subtotal := v_work + v_parts_via_work + v_parts_direct;

    SELECT COALESCE(tr.percent, 0) INTO v_tax_percent
    FROM receipts r LEFT JOIN tax_rates tr ON tr.id = r.tax_rate_id WHERE r.id = p_receipt_id;

    SELECT COALESCE(
        CASE
            WHEN dt.percent IS NOT NULL THEN v_subtotal * dt.percent / 100
            WHEN dt.fixed_amount IS NOT NULL THEN dt.fixed_amount
            ELSE 0
        END, 0
    ) INTO v_discount
    FROM receipts r LEFT JOIN discount_types dt ON dt.id = r.discount_type_id WHERE r.id = p_receipt_id;

    UPDATE receipts
    SET subtotal = v_subtotal,
        discount_amount = v_discount,
        tax_amount = (v_subtotal - v_discount) * v_tax_percent / 100,
        total_amount = (v_subtotal - v_discount) + ((v_subtotal - v_discount) * v_tax_percent / 100)
    WHERE id = p_receipt_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION generate_order_number()
RETURNS TRIGGER AS $$
BEGIN
    NEW.order_number := 'RO-' || TO_CHAR(NOW(), 'YYYYMMDD') || '-' || LPAD(NEXTVAL('order_number_seq')::TEXT, 4, '0');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION create_receipt_for_order()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO receipts (repair_order_id, subtotal, discount_amount, tax_amount, total_amount)
    VALUES (NEW.id, 0, 0, 0, 0);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION update_payment_status()
RETURNS TRIGGER AS $$
DECLARE
    v_total NUMERIC(12,2);
    v_paid NUMERIC(12,2);
BEGIN
    SELECT total_amount INTO v_total FROM receipts WHERE id = NEW.receipt_id;
    SELECT COALESCE(SUM(paid_amount), 0) INTO v_paid FROM receipt_payments WHERE receipt_id = NEW.receipt_id;
    
    IF v_paid >= v_total THEN
        UPDATE receipts SET payment_status = 'FULLY_PAID' WHERE id = NEW.receipt_id;
    ELSIF v_paid > 0 THEN
        UPDATE receipts SET payment_status = 'PARTIALLY_PAID' WHERE id = NEW.receipt_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION create_status_change_notification()
RETURNS TRIGGER AS $$
DECLARE
    v_client_id BIGINT;
    v_notifications_enabled BOOLEAN;
    v_status_name VARCHAR(50);
    v_order_number VARCHAR(50);
    v_client_full_name VARCHAR(300);
    v_sms_template TEXT;
    v_email_subject VARCHAR(200);
    v_email_template TEXT;
    v_final_message TEXT;
BEGIN
    SELECT ro.client_id, c.notifications_enabled, rs.name, ro.order_number,
           c.surname || ' ' || c.name || CASE WHEN c.patronymic IS NOT NULL AND c.patronymic <> '' THEN ' ' || c.patronymic ELSE '' END
    INTO v_client_id, v_notifications_enabled, v_status_name, v_order_number, v_client_full_name
    FROM repair_orders ro
    JOIN clients c ON c.id = ro.client_id
    JOIN repair_statuses rs ON rs.id = NEW.status_id
    WHERE ro.id = NEW.repair_order_id;

    IF v_notifications_enabled IS NULL OR v_notifications_enabled = FALSE THEN RETURN NEW; END IF;

    SELECT sms_template, email_subject, email_template
    INTO v_sms_template, v_email_subject, v_email_template
    FROM notification_templates WHERE trigger_event = 'status_change' AND is_active = TRUE LIMIT 1;

    IF v_sms_template IS NOT NULL THEN
        v_final_message := REPLACE(v_sms_template, '{status}', v_status_name);
        v_final_message := REPLACE(v_final_message, '{orderNumber}', COALESCE(v_order_number, ''));
        v_final_message := REPLACE(v_final_message, '{clientName}', COALESCE(v_client_full_name, ''));
        INSERT INTO notifications (client_id, repair_order_id, notification_type, message)
        VALUES (v_client_id, NEW.repair_order_id, 'SMS', v_final_message);
    END IF;

    IF v_email_template IS NOT NULL THEN
        v_final_message := REPLACE(v_email_template, '{status}', v_status_name);
        v_final_message := REPLACE(v_final_message, '{orderNumber}', COALESCE(v_order_number, ''));
        v_final_message := REPLACE(v_final_message, '{clientName}', COALESCE(v_client_full_name, ''));
        INSERT INTO notifications (client_id, repair_order_id, notification_type, message)
        VALUES (v_client_id, NEW.repair_order_id, 'EMAIL', COALESCE(v_email_subject, 'Статус заказа') || E'\n\n' || v_final_message);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION consume_inventory_item(p_item_id BIGINT, p_quantity INTEGER, p_repair_order_id BIGINT, p_employee_id BIGINT)
RETURNS BOOLEAN AS $$
DECLARE v_current_quantity INTEGER;
BEGIN
    SELECT quantity INTO v_current_quantity FROM inventory_items WHERE id = p_item_id FOR UPDATE;
    IF v_current_quantity IS NULL THEN RAISE EXCEPTION 'Товар с ID % не найден', p_item_id; END IF;
    IF v_current_quantity < p_quantity THEN RAISE EXCEPTION 'Недостаточно товара на складе. Доступно: %, запрошено: %', v_current_quantity, p_quantity; END IF;
    
    UPDATE inventory_items SET quantity = quantity - p_quantity WHERE id = p_item_id;
    INSERT INTO inventory_movements (inventory_item_id, movement_type, quantity, related_repair_order_id, performed_by, comment)
    VALUES (p_item_id, 'РАСХОД', p_quantity, p_repair_order_id, p_employee_id, 'Списание для заказа на ремонт');
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION trg_recalc_receipt_after_work()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN PERFORM recalc_receipt_total(OLD.receipt_id);
    ELSE PERFORM recalc_receipt_total(NEW.receipt_id); END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION trg_recalc_receipt_after_items()
RETURNS TRIGGER AS $$
DECLARE v_receipt_id BIGINT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.receipt_id IS NOT NULL THEN v_receipt_id := OLD.receipt_id;
        ELSE SELECT receipt_id INTO v_receipt_id FROM repair_works WHERE id = OLD.repair_work_id; END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.receipt_id IS NOT NULL THEN v_receipt_id := NEW.receipt_id;
        ELSIF OLD.receipt_id IS NOT NULL THEN v_receipt_id := OLD.receipt_id;
        ELSE SELECT receipt_id INTO v_receipt_id FROM repair_works WHERE id = NEW.repair_work_id; END IF;
    ELSE
        IF NEW.receipt_id IS NOT NULL THEN v_receipt_id := NEW.receipt_id;
        ELSE SELECT receipt_id INTO v_receipt_id FROM repair_works WHERE id = NEW.repair_work_id; END IF;
    END IF;
    IF v_receipt_id IS NOT NULL THEN PERFORM recalc_receipt_total(v_receipt_id); END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- ════════════════════════════════════════════════════════════════════════════
-- ТРИГГЕРЫ
-- ════════════════════════════════════════════════════════════════════════════

CREATE TRIGGER trg_generate_order_number BEFORE INSERT ON repair_orders FOR EACH ROW EXECUTE FUNCTION generate_order_number();
CREATE TRIGGER trg_create_receipt AFTER INSERT ON repair_orders FOR EACH ROW EXECUTE FUNCTION create_receipt_for_order();
CREATE TRIGGER trg_recalc_after_work AFTER INSERT OR UPDATE OR DELETE ON repair_works FOR EACH ROW EXECUTE FUNCTION trg_recalc_receipt_after_work();
CREATE TRIGGER trg_recalc_after_items AFTER INSERT OR UPDATE OR DELETE ON repair_work_items FOR EACH ROW EXECUTE FUNCTION trg_recalc_receipt_after_items();
CREATE TRIGGER trg_update_payment_status AFTER INSERT OR UPDATE ON receipt_payments FOR EACH ROW EXECUTE FUNCTION update_payment_status();
CREATE TRIGGER trg_status_change_notification AFTER INSERT ON status_history FOR EACH ROW EXECUTE FUNCTION create_status_change_notification();

-- ════════════════════════════════════════════════════════════════════════════
-- ИНДЕКСЫ (40 шт.)
-- ════════════════════════════════════════════════════════════════════════════

CREATE INDEX idx_audit_employee ON security_audit_log(employee_id);
CREATE INDEX idx_audit_date ON security_audit_log(created_at DESC);
CREATE INDEX idx_audit_event ON security_audit_log(event_type);
CREATE INDEX idx_audit_resource ON security_audit_log(resource_type, resource_id) WHERE resource_type IS NOT NULL;
CREATE INDEX idx_audit_failed_logins ON security_audit_log(employee_id, created_at) WHERE event_type = 'LOGIN_FAILED';

CREATE INDEX idx_repair_orders_client ON repair_orders(client_id);
CREATE INDEX idx_repair_orders_device ON repair_orders(device_id);
CREATE INDEX idx_repair_orders_status ON repair_orders(current_status_id);
CREATE INDEX idx_repair_orders_master ON repair_orders(assigned_master_id);
CREATE INDEX idx_repair_orders_priority ON repair_orders(priority_id);
CREATE INDEX idx_repair_orders_dates ON repair_orders(created_at, actual_completion_date);

CREATE INDEX idx_status_history_order ON status_history(repair_order_id);
CREATE INDEX idx_status_history_status ON status_history(status_id);
CREATE INDEX idx_status_history_date ON status_history(changed_at);

CREATE INDEX idx_devices_client ON devices(client_id);
CREATE INDEX idx_devices_model ON devices(model_id);

CREATE INDEX idx_repair_works_receipt ON repair_works(receipt_id);
CREATE INDEX idx_repair_works_employee ON repair_works(employee_id);

CREATE INDEX idx_repair_work_items_work ON repair_work_items(repair_work_id) WHERE repair_work_id IS NOT NULL;
CREATE INDEX idx_repair_work_items_receipt ON repair_work_items(receipt_id) WHERE receipt_id IS NOT NULL;
CREATE INDEX idx_repair_work_items_item ON repair_work_items(inventory_item_id);

CREATE INDEX idx_inventory_low_stock ON inventory_items(quantity) WHERE quantity < min_stock_level;
CREATE INDEX idx_inventory_in_stock ON inventory_items(in_stock);

CREATE INDEX idx_inventory_movements_item ON inventory_movements(inventory_item_id);
CREATE INDEX idx_inventory_movements_order ON inventory_movements(related_repair_order_id);
CREATE INDEX idx_inventory_movements_date ON inventory_movements(created_at);

CREATE INDEX idx_supply_requests_status ON supply_requests(status_id);
CREATE INDEX idx_supply_requests_supplier ON supply_requests(supplier_id);

CREATE INDEX idx_notifications_client ON notifications(client_id);
CREATE INDEX idx_notifications_status ON notifications(status) WHERE status = 'PENDING';
CREATE INDEX idx_notifications_retry ON notifications(retry_count, last_attempt) WHERE status = 'PENDING';

CREATE INDEX idx_receipts_order ON receipts(repair_order_id);
CREATE INDEX idx_receipt_payments_receipt ON receipt_payments(receipt_id);
CREATE INDEX idx_receipt_payments_transaction ON receipt_payments(transaction_id) WHERE transaction_id IS NOT NULL;

CREATE INDEX idx_supplier_invoices_request ON supplier_invoices(supply_request_id);
CREATE INDEX idx_supplier_invoices_supplier ON supplier_invoices(supplier_id);

CREATE INDEX idx_supplier_payments_request ON supplier_payments(supply_request_id);
CREATE INDEX idx_supplier_payments_transaction ON supplier_payments(transaction_id) WHERE transaction_id IS NOT NULL;

CREATE INDEX idx_device_locations_device ON device_locations(device_id);
CREATE INDEX idx_device_locations_date ON device_locations(moved_at);

-- ════════════════════════════════════════════════════════════════════════════
-- ПРЕДСТАВЛЕНИЯ ДЛЯ АНАЛИТИКИ
-- ════════════════════════════════════════════════════════════════════════════

CREATE VIEW v_master_workload AS
SELECT e.id, e.surname || ' ' || e.name as master_name, COUNT(DISTINCT ro.id) as active_orders,
       COUNT(DISTINCT rw.id) as completed_works, COALESCE(SUM(rw.price), 0) as total_revenue
FROM employees e
INNER JOIN employee_roles er ON er.employee_id = e.id
INNER JOIN roles r ON r.id = er.role_id AND r.name = 'TECHNICIAN'
LEFT JOIN repair_orders ro ON ro.assigned_master_id = e.id AND ro.actual_completion_date IS NULL
LEFT JOIN repair_works rw ON rw.employee_id = e.id
GROUP BY e.id, e.surname, e.name ORDER BY active_orders DESC;

CREATE VIEW v_top_malfunctions AS
SELECT d.description, COUNT(*) as malfunction_count, AVG(EXTRACT(EPOCH FROM (ro.actual_completion_date - ro.created_at))/3600) as avg_repair_hours
FROM diagnostics d JOIN repair_orders ro ON ro.id = d.repair_order_id
WHERE ro.actual_completion_date IS NOT NULL GROUP BY d.description ORDER BY malfunction_count DESC;

CREATE VIEW v_orders_by_status AS
SELECT rs.name as status_name, COUNT(*) as order_count, ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage
FROM repair_orders ro JOIN repair_statuses rs ON rs.id = ro.current_status_id
GROUP BY rs.name ORDER BY order_count DESC;

CREATE VIEW v_low_stock_items AS
SELECT id, name, quantity, min_stock_level, (min_stock_level - quantity) as shortage
FROM inventory_items WHERE quantity < min_stock_level AND in_stock = TRUE ORDER BY shortage DESC;

CREATE VIEW v_inventory_movements_summary AS
SELECT ii.name as item_name, im.movement_type, SUM(im.quantity) as total_quantity, COUNT(*) as operations_count
FROM inventory_movements im JOIN inventory_items ii ON ii.id = im.inventory_item_id
GROUP BY ii.name, im.movement_type ORDER BY ii.name, im.movement_type;

CREATE VIEW v_revenue_by_period AS
SELECT DATE_TRUNC('day', ro.created_at) as period_date, DATE_TRUNC('week', ro.created_at) as period_week, DATE_TRUNC('month', ro.created_at) as period_month,
       COUNT(*) as orders_count, SUM(r.total_amount) as total_revenue, SUM(r.subtotal) as subtotal,
       SUM(r.tax_amount) as total_tax, SUM(r.discount_amount) as total_discount, AVG(r.total_amount) as avg_order_value
FROM repair_orders ro JOIN receipts r ON r.repair_order_id = ro.id
WHERE ro.actual_completion_date IS NOT NULL AND r.payment_status = 'FULLY_PAID'
GROUP BY DATE_TRUNC('day', ro.created_at), DATE_TRUNC('week', ro.created_at), DATE_TRUNC('month', ro.created_at)
ORDER BY period_date DESC;

CREATE VIEW v_top_clients AS
SELECT c.id, c.surname || ' ' || c.name || COALESCE(' ' || c.patronymic, '') as client_full_name, c.phone, c.email,
       COUNT(DISTINCT ro.id) as total_orders, SUM(CASE WHEN r.payment_status = 'FULLY_PAID' THEN r.total_amount ELSE 0 END) as total_spent,
       AVG(CASE WHEN r.payment_status = 'FULLY_PAID' THEN r.total_amount ELSE NULL END) as avg_order_value, MAX(ro.created_at) as last_order_date
FROM clients c JOIN repair_orders ro ON ro.client_id = c.id JOIN receipts r ON r.repair_order_id = ro.id
GROUP BY c.id, c.surname, c.name, c.patronymic, c.phone, c.email ORDER BY total_orders DESC, total_spent DESC;

CREATE VIEW v_technician_performance AS
SELECT e.id, e.surname || ' ' || e.name as technician_name, COUNT(DISTINCT ro.id) as total_orders,
       COUNT(DISTINCT CASE WHEN ro.actual_completion_date IS NOT NULL THEN ro.id END) as completed_orders,
       AVG(EXTRACT(EPOCH FROM (ro.actual_completion_date - ro.created_at))/3600)::NUMERIC(10,2) as avg_completion_hours,
       SUM(rw.price) as total_labor_revenue, COUNT(DISTINCT rw.id) as total_works_performed
FROM employees e
INNER JOIN employee_roles er ON er.employee_id = e.id INNER JOIN roles r ON r.id = er.role_id AND r.name = 'TECHNICIAN'
LEFT JOIN repair_orders ro ON ro.assigned_master_id = e.id LEFT JOIN repair_works rw ON rw.employee_id = e.id
WHERE e.blocked = FALSE GROUP BY e.id, e.surname, e.name ORDER BY completed_orders DESC;

CREATE VIEW v_inventory_status AS
SELECT ii.id, ii.name, ii.quantity, ii.min_stock_level, ii.unit_price, ii.quantity * ii.unit_price as total_value,
       CASE WHEN ii.quantity = 0 THEN 'OUT_OF_STOCK' WHEN ii.quantity < ii.min_stock_level THEN 'LOW_STOCK'
            WHEN ii.quantity < ii.min_stock_level * 2 THEN 'MEDIUM_STOCK' ELSE 'GOOD_STOCK' END as stock_status,
       dw.name as wear_condition
FROM inventory_items ii LEFT JOIN degree_wears dw ON dw.id = ii.degree_wear_id WHERE ii.in_stock = TRUE
ORDER BY CASE WHEN ii.quantity = 0 THEN 1 WHEN ii.quantity < ii.min_stock_level THEN 2 ELSE 3 END, ii.name;

-- ════════════════════════════════════════════════════════════════════════════
-- НАЧАЛЬНЫЕ ДАННЫЕ
-- ════════════════════════════════════════════════════════════════════════════

INSERT INTO roles (name) VALUES ('ADMIN'), ('TECHNICIAN'), ('RECEPTIONIST') ON CONFLICT (name) DO NOTHING;

INSERT INTO repair_statuses (name, code, is_final) VALUES
('Новая', 'NEW', false), ('Принята', 'ACCEPTED', false), ('Диагностика', 'DIAGNOSTIC', false),
('Ожидает запчастей', 'WAITING_PARTS', false), ('Ожидает подтверждения клиента','WAITING_CLIENT', false),
('В ремонте', 'IN_REPAIR', false), ('Ремонт завершен', 'REPAIR_DONE', false), ('Готов к выдаче', 'READY', false),
('Выдан', 'ISSUED', true), ('Отменен', 'CANCELLED', true), ('Гарантийный случай', 'WARRANTY', false)
ON CONFLICT (name) DO NOTHING;

INSERT INTO supply_request_statuses (name) VALUES
('NEW'), ('AUTO_FORMED'), ('APPROVED'), ('ORDERED'), ('IN_TRANSIT'), ('DELIVERED'), ('PARTIALLY_DELIVERED'), ('CANCELLED')
ON CONFLICT (name) DO NOTHING;

INSERT INTO degree_wears (name, wear_percent) VALUES 
('Новое', 0), ('Отличное состояние', 5), ('Очень хорошее', 10), ('Хорошее', 25),
('Удовлетворительное', 50), ('Плохое', 75), ('Непригодное', 95)
ON CONFLICT (name) DO NOTHING;

INSERT INTO repair_priorities (name, sort_order, color_hex, description) VALUES 
('Стандартный', 3, '#6c757d', 'Обычный заказ без срочности'),
('Повышенный', 2, '#ffc107', 'Требуется выполнить быстрее стандартного срока'),
('Срочный', 1, '#fd7e14', 'Срочный заказ, выполнить в приоритетном порядке'),
('VIP клиент', 0, '#dc3545', 'VIP клиент, максимальный приоритет')
ON CONFLICT (name) DO NOTHING;

INSERT INTO device_types (name) VALUES 
('Ноутбук'), ('Настольный компьютер'), ('Моноблок'), ('Смартфон'), ('Планшет'),
('Принтер'), ('МФУ'), ('Монитор'), ('Телевизор'), ('Игровая консоль')
ON CONFLICT (name) DO NOTHING;

INSERT INTO notification_templates (name, trigger_event, sms_template, email_subject, email_template, is_active) VALUES
('Стандартное уведомление о смене статуса', 'status_change',
 'RepairLog: заказ {orderNumber} переведён в статус «{status}».',
 'Изменение статуса заказа {orderNumber} — RepairLog',
 'Здравствуйте, {clientName}!' || E'\n\n' || 'Ваш заказ № {orderNumber} переведён в статус: «{status}».' || E'\n\n' || 'Если у вас есть вопросы, свяжитесь с нашим сервисным центром.' || E'\n\n' || 'С уважением, команда RepairLog.',
 TRUE) ON CONFLICT (name) DO NOTHING;

INSERT INTO supply_settings (setting_key, setting_value, description) VALUES
('auto_reorder_enabled', 'false', 'Генерировать ли авто-заявки при низком остатке'),
('auto_approve_enabled', 'false', 'Подтверждать ли мелкие заявки автоматически'),
('auto_approve_max_amount', '5000.00', 'Порог суммы для авто-подтверждения (руб.)'),
('reorder_check_cron', '0 0 8 * * MON-SAT', 'Расписание проверки остатков (cron)'),
('consolidation_enabled', 'false', 'Объединять ли заявки к одному поставщику'),
('default_reorder_multiplier', '1.5', 'Множитель к среднему расходу при расчёте объёма закупки'),
('days_for_consumption_avg', '30', 'Период для расчёта среднего расхода (дней)'),
('price_update_cron', '0 0 6 * * MON-SAT', 'Расписание обновления цен (cron)'),
('monitoring_service_url', 'http://monitoring-service:8081', 'URL Сервиса Мониторинга')
ON CONFLICT (setting_key) DO NOTHING;

INSERT INTO tax_rates (name, percent, is_active) VALUES
('НДС 20%', 20.00, TRUE),
('Без НДС', 0.00, TRUE)
ON CONFLICT (name) DO NOTHING;

DO $$
DECLARE
    v_admin_id BIGINT;
    v_admin_role_id BIGINT;
BEGIN
    SELECT id INTO v_admin_role_id FROM roles WHERE name = 'ADMIN';
    INSERT INTO employees (name, surname, patronymic, date_birth, login, password, blocked, created_at)
    VALUES ('Системный', 'Администратор', 'Системович', '1990-01-01', 'admin',
            '$2a$12$7QpZz8O/aooezNlBOPXTqud0TTzMoEsg8OLQSy7/hJrphwbo4vWlq', FALSE, NOW())
    ON CONFLICT (login) DO NOTHING RETURNING id INTO v_admin_id;
    
    IF v_admin_id IS NOT NULL THEN
        INSERT INTO employee_roles (employee_id, role_id) VALUES (v_admin_id, v_admin_role_id) ON CONFLICT DO NOTHING;
        RAISE NOTICE 'Создан администратор с логином: admin и паролем: Admin123!';
    END IF;
END $$;

-- ════════════════════════════════════════════════════════════════════════════
-- ЗАВЕРШЕНИЕ ИНИЦИАЛИЗАЦИИ
-- ════════════════════════════════════════════════════════════════════════════

DO $$
BEGIN
    RAISE NOTICE '════════════════════════════════════════════════════════';
    RAISE NOTICE 'База данных CRM RepairLog успешно инициализирована!';
    RAISE NOTICE '════════════════════════════════════════════════════════';
    RAISE NOTICE 'Создано:';
    RAISE NOTICE '- 34 таблицы';
    RAISE NOTICE '- 40 индексов';
    RAISE NOTICE '- 9 представлений для отчетов';
    RAISE NOTICE '- 6 триггеров';
    RAISE NOTICE '- 8 функций (включая служебные для триггеров)';
    RAISE NOTICE '- Начальные данные системы';
    RAISE NOTICE '- Первый администратор (login: admin, password: Admin123!)';
    RAISE NOTICE '════════════════════════════════════════════════════════';
    RAISE NOTICE 'ВАЖНО: Измените пароль администратора при первом входе!';
    RAISE NOTICE '════════════════════════════════════════════════════════';
END $$;




-- ════════════════════════════════════════════════════════════════════════════
-- ТЕСТОВЫЕ ДАННЫЕ: СПРАВОЧНИКИ И КЛИЕНТЫ
-- ════════════════════════════════════════════════════════════════════════════

-- 1. Бренды (Производители)
INSERT INTO brands (name) VALUES
('Apple'),
('Samsung'),
('Xiaomi'),
('Lenovo'),
('ASUS'),
('HP')
ON CONFLICT (name) DO NOTHING;

-- 2. Модели устройств (Привязка к брендам через подзапрос)
INSERT INTO models (name, brand_id)
SELECT 'iPhone 13 Pro', id FROM brands WHERE name = 'Apple' UNION ALL
SELECT 'iPhone 14', id FROM brands WHERE name = 'Apple' UNION ALL
SELECT 'MacBook Air M2', id FROM brands WHERE name = 'Apple' UNION ALL
SELECT 'Galaxy S22 Ultra', id FROM brands WHERE name = 'Samsung' UNION ALL
SELECT 'Galaxy A53', id FROM brands WHERE name = 'Samsung' UNION ALL
SELECT 'Redmi Note 11', id FROM brands WHERE name = 'Xiaomi' UNION ALL
SELECT 'ThinkPad X1 Carbon', id FROM brands WHERE name = 'Lenovo' UNION ALL
SELECT 'ROG Zephyrus G14', id FROM brands WHERE name = 'ASUS'
ON CONFLICT (name, brand_id) DO NOTHING;

-- 3. Клиенты (С учетом требований 152-ФЗ и настроек уведомлений)
INSERT INTO clients (name, surname, patronymic, date_birth, phone, email, consent_given, consent_date, notifications_enabled) VALUES
('Иван', 'Иванов', 'Иванович', '1985-05-15', '+79991112233', 'i.ivanov@example.com', TRUE, NOW(), TRUE),
('Петр', 'Петров', 'Петрович', '1992-11-20', '+79994445566', 'p.petrov@example.com', TRUE, NOW(), FALSE),
('Елена', 'Сидорова', NULL, '1998-03-08', '+79997778899', 'e.sidorova@example.com', TRUE, NOW(), TRUE)
ON CONFLICT (phone) DO NOTHING;


-- 4. Типы скидок (Процентные и фиксированные, с учетом CHECK-ограничений)
INSERT INTO discount_types (name, percent, fixed_amount) VALUES
('Скидка 5%', 5.00, NULL),
('Пенсионер', NULL, 500.00),
('Скидка 10%', 10.00, NULL)
ON CONFLICT (name) DO NOTHING;

-- 5. Складские позиции (Запчасти для тестирования списания)
-- Используется частичный индекс ON CONFLICT, так как serial_number может быть NULL
INSERT INTO inventory_items (name, serial_number, degree_wear_id, is_device, unit_price, quantity, in_stock, min_stock_level)
SELECT 'Дисплей iPhone 13 Pro (Оригинал)', 'SN-DISP-IP13P-001', dw.id, FALSE, 15000.00, 5, TRUE, 2
FROM degree_wears dw WHERE dw.name = 'Новое'
UNION ALL
SELECT 'Аккумулятор Samsung S22', 'SN-BAT-S22-001', dw.id, FALSE, 2500.00, 15, TRUE, 5
FROM degree_wears dw WHERE dw.name = 'Новое'
UNION ALL
SELECT 'Клавиатура Lenovo ThinkPad (Б/У)', NULL, dw.id, FALSE, 3500.00, 3, TRUE, 1
FROM degree_wears dw WHERE dw.name = 'Хорошее'
ON CONFLICT (serial_number) WHERE serial_number IS NOT NULL DO NOTHING;