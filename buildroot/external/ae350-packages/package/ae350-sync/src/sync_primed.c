/* SPDX-License-Identifier: MIT */
/* Author: Rosemary_HSN */
#include <stdint.h>

static inline uint32_t primed_load(volatile uint32_t *p)
{
	return *(volatile uint32_t *)p;
}

static inline uint32_t primed_cas(volatile uint32_t *p, uint32_t expected, uint32_t desired)
{
	uint32_t old, tmp;
	__asm__ __volatile__(
		".option push\n"
		".option arch,+a\n"
		"1:\tlw %0, (%2)\n"
		"\tfence r,rw\n"
		"\tlr.w.aqrl %0, (%2)\n"
		"\tbne %0, %3, 1f\n"
		"\tsc.w.aqrl %1, %4, (%2)\n"
		"\tbnez %1, 1b\n"
		"1:\n"
		".option pop\n"
		: "=&r"(old), "=&r"(tmp)
		: "r"(p), "r"(expected), "r"(desired)
		: "memory");
	return old;
}

#define FETCH_OP(cname, sname, expr) \
uint32_t cname(volatile void *ptr, uint32_t v) __asm__(sname); \
uint32_t cname(volatile void *ptr, uint32_t v) \
{ \
	volatile uint32_t *p = (volatile uint32_t *)ptr; \
	uint32_t old, newv; \
	do { \
		old = primed_load(p); \
		newv = (expr); \
	} while (primed_cas(p, old, newv) != old); \
	return old; \
}

#define FETCH_NEW_OP(cname, sname, expr) \
uint32_t cname(volatile void *ptr, uint32_t v) __asm__(sname); \
uint32_t cname(volatile void *ptr, uint32_t v) \
{ \
	volatile uint32_t *p = (volatile uint32_t *)ptr; \
	uint32_t old, newv; \
	do { \
		old = primed_load(p); \
		newv = (expr); \
	} while (primed_cas(p, old, newv) != old); \
	return newv; \
}

FETCH_OP(ae350_sync_fetch_and_add_4, "__sync_fetch_and_add_4", old + v)
FETCH_OP(ae350_sync_fetch_and_sub_4, "__sync_fetch_and_sub_4", old - v)
FETCH_OP(ae350_sync_fetch_and_and_4, "__sync_fetch_and_and_4", old & v)
FETCH_OP(ae350_sync_fetch_and_or_4,  "__sync_fetch_and_or_4",  old | v)
FETCH_OP(ae350_sync_fetch_and_xor_4, "__sync_fetch_and_xor_4", old ^ v)
FETCH_OP(ae350_sync_fetch_and_nand_4,"__sync_fetch_and_nand_4", ~(old & v))

FETCH_NEW_OP(ae350_sync_add_and_fetch_4, "__sync_add_and_fetch_4", old + v)
FETCH_NEW_OP(ae350_sync_sub_and_fetch_4, "__sync_sub_and_fetch_4", old - v)
FETCH_NEW_OP(ae350_sync_and_and_fetch_4, "__sync_and_and_fetch_4", old & v)
FETCH_NEW_OP(ae350_sync_or_and_fetch_4,  "__sync_or_and_fetch_4",  old | v)
FETCH_NEW_OP(ae350_sync_xor_and_fetch_4, "__sync_xor_and_fetch_4", old ^ v)
FETCH_NEW_OP(ae350_sync_nand_and_fetch_4,"__sync_nand_and_fetch_4", ~(old & v))

uint32_t ae350_sync_val_compare_and_swap_4(volatile void *ptr, uint32_t oldv, uint32_t newv)
	__asm__("__sync_val_compare_and_swap_4");
uint32_t ae350_sync_val_compare_and_swap_4(volatile void *ptr, uint32_t oldv, uint32_t newv)
{
	return primed_cas((volatile uint32_t *)ptr, oldv, newv);
}

int ae350_sync_bool_compare_and_swap_4(volatile void *ptr, uint32_t oldv, uint32_t newv)
	__asm__("__sync_bool_compare_and_swap_4");
int ae350_sync_bool_compare_and_swap_4(volatile void *ptr, uint32_t oldv, uint32_t newv)
{
	return primed_cas((volatile uint32_t *)ptr, oldv, newv) == oldv;
}

uint32_t ae350_sync_lock_test_and_set_4(volatile void *ptr, uint32_t v)
	__asm__("__sync_lock_test_and_set_4");
uint32_t ae350_sync_lock_test_and_set_4(volatile void *ptr, uint32_t v)
{
	volatile uint32_t *p = (volatile uint32_t *)ptr;
	uint32_t old;
	do {
		old = primed_load(p);
	} while (primed_cas(p, old, v) != old);
	return old;
}

void ae350_sync_lock_release_4(volatile void *ptr) __asm__("__sync_lock_release_4");
void ae350_sync_lock_release_4(volatile void *ptr)
{
	*(volatile uint32_t *)ptr = 0;
	__asm__ __volatile__("fence rw,w" ::: "memory");
}

void ae350_sync_synchronize(void) __asm__("__sync_synchronize");
void ae350_sync_synchronize(void)
{
	__asm__ __volatile__("fence rw,rw" ::: "memory");
}

uint32_t ae350_atomic_fetch_add_4(volatile void *ptr, uint32_t v, int memorder)
	__asm__("__atomic_fetch_add_4");
uint32_t ae350_atomic_fetch_add_4(volatile void *ptr, uint32_t v, int memorder)
{
	volatile uint32_t *p = (volatile uint32_t *)ptr;
	uint32_t old, newv;
	(void)memorder;
	do {
		old = primed_load(p);
		newv = old + v;
	} while (primed_cas(p, old, newv) != old);
	return old;
}

uint32_t ae350_atomic_fetch_sub_4(volatile void *ptr, uint32_t v, int memorder)
	__asm__("__atomic_fetch_sub_4");
uint32_t ae350_atomic_fetch_sub_4(volatile void *ptr, uint32_t v, int memorder)
{
	volatile uint32_t *p = (volatile uint32_t *)ptr;
	uint32_t old, newv;
	(void)memorder;
	do {
		old = primed_load(p);
		newv = old - v;
	} while (primed_cas(p, old, newv) != old);
	return old;
}
