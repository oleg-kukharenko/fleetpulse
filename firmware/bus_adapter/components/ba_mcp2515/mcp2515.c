#include "mcp2515.h"

#include <string.h>

#include "driver/spi_master.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

// SPI instructions (datasheet §12).
#define OP_RESET 0xC0
#define OP_READ 0x03
#define OP_WRITE 0x02
#define OP_MODIFY 0x05
#define OP_RTS_TXB0 0x81

#define REG_EFLG 0x2D
#define REG_TEC 0x1C
#define REG_TXB0CTRL 0x30
#define REG_TXB0SIDH 0x31
#define REG_RXB0CTRL 0x60
#define REG_RXB0SIDH 0x61
#define REG_RXB1CTRL 0x70
#define REG_RXB1SIDH 0x71

#define INTF_RX0IF 0x01
#define INTF_RX1IF 0x02
#define TXREQ 0x08
#define OPMOD_MASK 0xE0
#define SIDL_IDE 0x08
#define SIDL_SRR 0x10
#define DLC_RTR 0x40

static spi_device_handle_t s_dev;
static uint32_t s_mode_timeout_ms;

static esp_err_t xfer(const uint8_t *tx, uint8_t *rx, int n) {
    spi_transaction_t t = {.length = (size_t)n * 8, .tx_buffer = tx, .rx_buffer = rx};
    return spi_device_polling_transmit(s_dev, &t);
}

esp_err_t mcp2515_init(const mcp2515_bus_t *bus) {
    spi_bus_config_t bc = {
        .sclk_io_num = bus->sck,
        .mosi_io_num = bus->mosi,
        .miso_io_num = bus->miso,
        .quadwp_io_num = -1,
        .quadhd_io_num = -1,
        .max_transfer_sz = 32,
    };
    esp_err_t err = spi_bus_initialize(SPI2_HOST, &bc, SPI_DMA_DISABLED);
    if (err != ESP_OK) return err;
    spi_device_interface_config_t dc = {
        .mode = 0,  // MCP2515: SPI mode 0,0 or 1,1
        .clock_speed_hz = bus->clock_hz,
        .spics_io_num = bus->cs,
        .queue_size = bus->queue_len,
    };
    s_mode_timeout_ms = bus->mode_timeout_ms;
    err = spi_bus_add_device(SPI2_HOST, &dc, &s_dev);
    if (err != ESP_OK) return err;
    err = mcp2515_reset();
    vTaskDelay(pdMS_TO_TICKS(bus->reset_wait_ms));
    return err;
}

esp_err_t mcp2515_reset(void) {
    uint8_t op = OP_RESET;
    return xfer(&op, NULL, 1);
}

esp_err_t mcp2515_read(uint8_t reg, uint8_t *buf, int n) {
    uint8_t tx[2 + 16] = {OP_READ, reg};
    uint8_t rx[2 + 16];
    if (n > 16) return ESP_ERR_INVALID_SIZE;
    esp_err_t err = xfer(tx, rx, 2 + n);
    if (err == ESP_OK) memcpy(buf, rx + 2, (size_t)n);
    return err;
}

esp_err_t mcp2515_write(uint8_t reg, const uint8_t *buf, int n) {
    uint8_t tx[2 + 16] = {OP_WRITE, reg};
    if (n > 16) return ESP_ERR_INVALID_SIZE;
    memcpy(tx + 2, buf, (size_t)n);
    return xfer(tx, NULL, 2 + n);
}

esp_err_t mcp2515_modify(uint8_t reg, uint8_t mask, uint8_t value) {
    uint8_t tx[4] = {OP_MODIFY, reg, mask, value};
    return xfer(tx, NULL, 4);
}

esp_err_t mcp2515_set_timing(const mcp2515_timing_t *t) {
    uint8_t cnf[3] = {t->cnf3, t->cnf2, t->cnf1};  // CNF3, CNF2, CNF1 are consecutive
    return mcp2515_write(MCP2515_CNF3, cnf, 3);
}

esp_err_t mcp2515_set_mode(mcp2515_mode_t mode) {
    esp_err_t err = mcp2515_modify(MCP2515_CANCTRL, OPMOD_MASK, (uint8_t)mode);
    if (err != ESP_OK) return err;
    TickType_t start = xTaskGetTickCount();
    for (;;) {
        uint8_t stat;
        err = mcp2515_read(MCP2515_CANSTAT, &stat, 1);
        if (err != ESP_OK) return err;
        if ((stat & OPMOD_MASK) == (uint8_t)mode) return ESP_OK;
        if (xTaskGetTickCount() - start > pdMS_TO_TICKS(s_mode_timeout_ms)) return ESP_ERR_TIMEOUT;
        vTaskDelay(1);
    }
}

esp_err_t mcp2515_accept_all(void) {
    // RXM = 11: receive any message; BUKT: RXB0 rolls over into RXB1.
    esp_err_t err = mcp2515_modify(REG_RXB0CTRL, 0x64, 0x64);
    if (err == ESP_OK) err = mcp2515_modify(REG_RXB1CTRL, 0x60, 0x60);
    if (err == ESP_OK) {
        uint8_t inte = INTF_RX0IF | INTF_RX1IF;
        err = mcp2515_write(MCP2515_CANINTE, &inte, 1);
    }
    return err;
}

static void encode_id(const mcp2515_frame_t *f, uint8_t id[4]) {
    if (f->extended) {
        id[0] = (uint8_t)(f->id >> 21);
        id[1] = (uint8_t)((((f->id >> 18) & 0x07) << 5) | SIDL_IDE | ((f->id >> 16) & 0x03));
        id[2] = (uint8_t)(f->id >> 8);
        id[3] = (uint8_t)f->id;
    } else {
        id[0] = (uint8_t)(f->id >> 3);
        id[1] = (uint8_t)((f->id & 0x07) << 5);
        id[2] = id[3] = 0;
    }
}

esp_err_t mcp2515_send(const mcp2515_frame_t *f) {
    uint8_t ctrl;
    esp_err_t err = mcp2515_read(REG_TXB0CTRL, &ctrl, 1);
    if (err != ESP_OK) return err;
    if (ctrl & TXREQ) return ESP_ERR_INVALID_STATE;  // previous frame still pending
    uint8_t buf[13];
    encode_id(f, buf);
    buf[4] = (uint8_t)((f->dlc & 0x0F) | (f->rtr ? DLC_RTR : 0));
    memcpy(buf + 5, f->data, 8);
    err = mcp2515_write(REG_TXB0SIDH, buf, 13);
    if (err != ESP_OK) return err;
    uint8_t op = OP_RTS_TXB0;
    return xfer(&op, NULL, 1);
}

static void decode(const uint8_t b[13], mcp2515_frame_t *f) {
    f->extended = (b[1] & SIDL_IDE) != 0;
    if (f->extended) {
        f->id = ((uint32_t)b[0] << 21) | ((uint32_t)(b[1] >> 5) << 18) | ((uint32_t)(b[1] & 0x03) << 16) |
                ((uint32_t)b[2] << 8) | b[3];
        f->rtr = (b[4] & DLC_RTR) != 0;
    } else {
        f->id = ((uint32_t)b[0] << 3) | (b[1] >> 5);
        f->rtr = (b[1] & SIDL_SRR) != 0;
    }
    f->dlc = b[4] & 0x0F;
    if (f->dlc > 8) f->dlc = 8;
    memcpy(f->data, b + 5, 8);
}

esp_err_t mcp2515_receive(mcp2515_frame_t *f) {
    uint8_t intf;
    esp_err_t err = mcp2515_read(MCP2515_CANINTF, &intf, 1);
    if (err != ESP_OK) return err;
    uint8_t reg, flag;
    if (intf & INTF_RX0IF) {
        reg = REG_RXB0SIDH;
        flag = INTF_RX0IF;
    } else if (intf & INTF_RX1IF) {
        reg = REG_RXB1SIDH;
        flag = INTF_RX1IF;
    } else {
        return ESP_ERR_NOT_FOUND;
    }
    uint8_t b[13];
    err = mcp2515_read(reg, b, 13);
    if (err != ESP_OK) return err;
    decode(b, f);
    return mcp2515_modify(MCP2515_CANINTF, flag, 0);
}

esp_err_t mcp2515_errors(uint8_t *eflg, uint8_t *tec, uint8_t *rec) {
    uint8_t c[2];
    esp_err_t err = mcp2515_read(REG_EFLG, eflg, 1);
    if (err == ESP_OK) err = mcp2515_read(REG_TEC, c, 2);  // TEC, REC consecutive
    if (err == ESP_OK) {
        *tec = c[0];
        *rec = c[1];
    }
    return err;
}

#define INTF_MERRF 0x80
#define EFLG_RXOVR 0xC0

esp_err_t mcp2515_diag(mcp2515_diag_t *out) {
    uint8_t stat, intf, eflg;
    esp_err_t err = mcp2515_read(MCP2515_CANSTAT, &stat, 1);
    if (err == ESP_OK) err = mcp2515_read(MCP2515_CANINTF, &intf, 1);
    if (err == ESP_OK) err = mcp2515_read(REG_EFLG, &eflg, 1);
    if (err != ESP_OK) return err;
    out->opmode = stat & OPMOD_MASK;
    out->message_error = (intf & INTF_MERRF) != 0;
    out->rx_overflow = (eflg & EFLG_RXOVR) != 0;
    if (out->message_error) err = mcp2515_modify(MCP2515_CANINTF, INTF_MERRF, 0);
    if (err == ESP_OK && out->rx_overflow) err = mcp2515_modify(REG_EFLG, EFLG_RXOVR, 0);
    return err;
}
