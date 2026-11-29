"""Wrap the authorized Railway label on Letter paper without scaling its barcode."""
from io import BytesIO
from pathlib import Path

from pypdf import PdfReader, PdfWriter, Transformation
from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas

root = Path(__file__).resolve().parent.parent
source = root / "build/tt07-20261128/railway-label-original.pdf"
out = root / "output/pdf/TT07-etiqueta-carta.pdf"
label = PdfReader(source)
assert len(label.pages) == 1, "One fictional label required"
page = label.pages[0]
assert abs(float(page.mediabox.width) - 100 * mm) < 0.1
assert abs(float(page.mediabox.height) - 50 * mm) < 0.1
assert "M-1300F9EEC2664DDB9EB0FD689D24DB54" in page.extract_text()

buffer = BytesIO()
c = canvas.Canvas(buffer, pagesize=letter)
c.setTitle("TT-07 - Etiqueta ficticia para prueba de lectura")
c.setAuthor("LIDIA - Pruebas TT-07")
c.setFillColorRGB(0.06, 0.25, 0.24)
c.setFont("Helvetica-Bold", 19)
c.drawString(42, 742, "ETIQUETA FICTICIA - TT-07")
c.setFillColorRGB(0.15, 0.18, 0.2)
c.setFont("Helvetica", 11)
for y, text in [
    (714, "Prueba de software. Sin uso clinico. No pegar en muestras reales."),
    (680, "1. Imprime en papel Carta, tamano real / escala 100 %."),
    (662, "2. Desactiva Ajustar a pagina. Usa calidad normal o alta."),
    (644, "3. Mide la linea inferior: debe medir exactamente 10 cm."),
    (626, "4. En LIDIA QA abre Escanear muestra y enfoca las barras."),
    (608, "5. Verifica ORD-000005 y el paciente ficticio antes de confirmar."),
]:
    c.drawString(42, y, text)

x, y = 42, 420
c.setStrokeColorRGB(0.65, 0.7, 0.7)
c.setDash(3, 3)
c.rect(x - 4, y - 4, 100 * mm + 8, 50 * mm + 8)
c.setDash()
c.setFillColorRGB(0.3, 0.35, 0.35)
c.setFont("Helvetica", 9)
c.drawString(42, 394, "Etiqueta original de Railway: 100 x 50 mm, sin reescalado.")
c.setStrokeColorRGB(0, 0, 0)
c.setLineWidth(0.7)
c.line(42, 346, 42 + 100 * mm, 346)
c.line(42, 340, 42, 352)
c.line(42 + 100 * mm, 340, 42 + 100 * mm, 352)
c.drawString(42, 325, "Control de escala: 100 mm / 10 cm")
c.drawString(42, 282, "Esta hoja no acredita una impresion fisica ni una lectura con pistola.")
c.drawString(42, 267, "Registrar el resultado real de la prueba; no completar datos por suposicion.")
c.save()
buffer.seek(0)
sheet = PdfReader(buffer).pages[0]
sheet.merge_transformed_page(page, Transformation().translate(x, y))
writer = PdfWriter()
writer.add_page(sheet)
out.parent.mkdir(parents=True, exist_ok=True)
with out.open("wb") as stream:
    writer.write(stream)
check = PdfReader(out)
assert len(check.pages) == 1
assert "ORD-000005" in check.pages[0].extract_text()
print("letter_sheet_ready=true; original_label_scale=1; physical_print_confirmed=false")
