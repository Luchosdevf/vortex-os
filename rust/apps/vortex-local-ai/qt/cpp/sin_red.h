// Los QML de la IA local no descargan nada de internet: una respuesta o una nota con una imagen remota haría que
// la app visitara esa dirección sola. Todo lo de fuera lo pide Rust; aquí solo se leen archivos.
#pragma once
#include <QtNetwork/QNetworkAccessManager>
#include <QtNetwork/QNetworkReply>
#include <QtNetwork/QNetworkRequest>
#include <QtQml/QQmlNetworkAccessManagerFactory>

class SinRed : public QNetworkAccessManager
{
protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &pedido, QIODevice *salida) override
    {
        const QString esquema = pedido.url().scheme();
        if (esquema == QLatin1String("file") || esquema == QLatin1String("qrc") || esquema == QLatin1String("data"))
            return QNetworkAccessManager::createRequest(op, pedido, salida);
        QNetworkRequest nada(pedido);
        // En su lugar, un punto transparente: no abre ninguna conexión ni llena el registro de errores.
        nada.setUrl(QUrl(QStringLiteral("data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")));
        return QNetworkAccessManager::createRequest(QNetworkAccessManager::GetOperation, nada, nullptr);
    }
};

class FabricaSinRed : public QQmlNetworkAccessManagerFactory
{
public:
    QNetworkAccessManager *create(QObject *padre) override
    {
        auto *red = new SinRed;
        red->setParent(padre);
        return red;
    }
};
