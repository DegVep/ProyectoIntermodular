// Proyecto Intermodular - Dominia - dominia.js
// Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
// SPDX-License-Identifier: CC-BY-NC-SA-4.0
//
// Mejoras opcionales. La web funciona y se ve igual sin JavaScript:
//   1. Las secciones con la clase "revelar" aparecen al bajar por la página.
//   2. En contratar.html calcula el precio total según el plan y los meses.

// Marca que hay JavaScript: el CSS solo oculta las secciones "revelar" si existe esta clase
document.documentElement.classList.add("js");

// ---------- 1. Aparecer al bajar por la página ----------

const secciones = document.querySelectorAll(".revelar");

if ("IntersectionObserver" in window) {
    const observador = new IntersectionObserver(function (entradas) {
        entradas.forEach(function (entrada) {
            if (entrada.isIntersecting) {
                entrada.target.classList.add("visible");
                observador.unobserve(entrada.target);   // solo se anima la primera vez
            }
        });
    }, { threshold: 0.15 });
    secciones.forEach(function (seccion) {
        observador.observe(seccion);
    });
} else {
    // Navegador antiguo sin IntersectionObserver: se muestra todo sin animación
    secciones.forEach(function (seccion) {
        seccion.classList.add("visible");
    });
}

// ---------- 2. Calculadora de precio (contratar.html) ----------

const formulario = document.getElementById("form-contratar");

if (formulario) {
    const precios = { basico: 3, pro: 7, empresa: 15 };   // euros al mes, sin IVA
    const IVA = 0.21;
    const total = document.getElementById("total");
    const detalle = document.getElementById("detalle-precio");

    function calcularPrecio() {
        const plan = formulario.plan.value;
        const meses = Number(formulario.meses.value);
        if (!plan) {
            total.value = "Elige un plan";
            detalle.textContent = "";
            return;
        }
        // Pagando un año (12 meses) se pagan solo 10: 2 meses gratis
        const mesesPagados = meses === 12 ? 10 : meses;
        const base = precios[plan] * mesesPagados;
        const conIva = base * (1 + IVA);
        total.value = conIva.toFixed(2).replace(".", ",") + " €";
        const textoMeses = mesesPagados === 1 ? " mes" : " meses";
        detalle.textContent = precios[plan] + " € × " + mesesPagados + textoMeses + " = " + base + " € + 21 % de IVA"
            + (meses === 12 ? " (2 meses gratis)" : "");
    }

    formulario.addEventListener("change", calcularPrecio);
    formulario.addEventListener("reset", function () {
        setTimeout(calcularPrecio, 0);   // espera a que el formulario se vacíe
    });
    calcularPrecio();
}
