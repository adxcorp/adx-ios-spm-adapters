//
//  ADXVungleInterstitialAd.m
//  ADXLibrary-LiftOff
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXVungleInterstitialAd.h"
#import "ADXVungleAdapter.h"

#import <ADXLibrary/ADXAdLogEvent.h>
#import <VungleAdsSDK/VungleAdsSDK.h>

@interface ADXVungleInterstitialAd () <VungleInterstitialDelegate>
@property (strong) VungleInterstitial *interstitialAd;
@property (assign) BOOL loading;
@property (assign) BOOL adLoaded;
@property (assign) BOOL presenting;
@end

@implementation ADXVungleInterstitialAd

@synthesize delegate;
@synthesize adNetworkInfo;

- (BOOL)isLoaded {
    return self.adLoaded && [self.interstitialAd canPlayAd];
}

- (void)loadAdWithMediationData:(ADXMediationData *)mediation {
    ADXDebugLog(@"loadAdWithMediationData");
    if (self.loading || self.presenting) {
        return;
    }

    [self prepareToLoadNewAd];
    NSDictionary *configuration = mediation.customEventParams;
    NSString *placementId = configuration[@"placement_id"];
    if (![placementId isKindOfClass:NSString.class] || !placementId.length) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorInvalidRequest
                                      description:@"Liftoff requires placement_id."];
        [self didFailToLoadAd:error];
        return;
    }

    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [ADXVungleAdapter initializeSdkWithConfiguration:configuration
                                    completionHandler:^(BOOL success, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (!success) {
            [strongSelf didFailToLoadAd:error ?: [NSError errorWithDomain:ADXVungleErrorDomain
                                                                     code:ADXAdErrorSdkNotInitialize]];
            return;
        }

        strongSelf.interstitialAd = [[VungleInterstitial alloc] initWithPlacementId:placementId];
        strongSelf.interstitialAd.delegate = strongSelf;
        NSString *requestEvent = [NSString stringWithFormat:@"%@. Placement ID - %@",
                                                          ADXAdEventLoad, placementId];
        ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, requestEvent);
        [strongSelf.interstitialAd load:nil];
    }];
}

- (void)showAdFromRootViewController:(UIViewController *)rootViewController {
    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventShow);
    if (!self.isLoaded || rootViewController == nil) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorUnknown
                                      description:@"Liftoff interstitial is not ready to show."];
        [self didFailToShowAd:error];
        return;
    }

    self.adLoaded = NO;
    self.presenting = YES;
    [self.interstitialAd presentWith:rootViewController];
}

- (void)prepareToLoadNewAd {
    self.loading = NO;
    self.adLoaded = NO;
    self.presenting = NO;
    self.interstitialAd.delegate = nil;
    self.interstitialAd = nil;
}

- (void)didFailToLoadAd:(NSError *)error {
    [self prepareToLoadNewAd];
    ADXLogEventError(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventLoadFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToLoadAdWithError:)]) {
        [self.delegate didFailToLoadAdWithError:error];
    }
}

- (void)didFailToShowAd:(NSError *)error {
    ADXLogEventError(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventShowFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
        [self.delegate didFailToShowAdWithError:error];
    }
}

#pragma mark - VungleInterstitialDelegate

- (void)interstitialAdDidLoad:(VungleInterstitial *)interstitial {
    if (interstitial != self.interstitialAd || !self.loading) {
        return;
    }

    self.loading = NO;
    self.adLoaded = YES;
    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventLoaded);
    if ([self.delegate respondsToSelector:@selector(didLoadAd)]) {
        [self.delegate didLoadAd];
    }
}

- (void)interstitialAdDidFailToLoad:(VungleInterstitial *)interstitial withError:(NSError *)error {
    if (interstitial == self.interstitialAd && self.loading) {
        [self didFailToLoadAd:error];
    }
}

- (void)interstitialAdDidTrackImpression:(VungleInterstitial *)interstitial {
    if (interstitial != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventShown);
    if ([self.delegate respondsToSelector:@selector(willPresentScreen)]) {
        [self.delegate willPresentScreen];
    }
}

- (void)interstitialAdDidFailToPresent:(VungleInterstitial *)interstitial withError:(NSError *)error {
    if (interstitial == self.interstitialAd && self.presenting) {
        [self prepareToLoadNewAd];
        [self didFailToShowAd:error];
    }
}

- (void)interstitialAdDidClick:(VungleInterstitial *)interstitial {
    if (interstitial != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventClick);
    if ([self.delegate respondsToSelector:@selector(didClickAd)]) {
        [self.delegate didClickAd];
    }
}

- (void)interstitialAdWillClose:(VungleInterstitial *)interstitial {
    if (interstitial == self.interstitialAd && self.presenting &&
        [self.delegate respondsToSelector:@selector(willDismissScreen)]) {
        [self.delegate willDismissScreen];
    }
}

- (void)interstitialAdDidClose:(VungleInterstitial *)interstitial {
    if (interstitial != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeInterstitial, ADXAdEventClose);
    [self prepareToLoadNewAd];
    if ([self.delegate respondsToSelector:@selector(didDismissScreen)]) {
        [self.delegate didDismissScreen];
    }
}

@end
